-- Additive rollout. The old text keys remain valid for installed clients and checkout RPCs.
set local lock_timeout = '4s';
alter table public.product_variants add column is_sellable boolean not null default true,
 add column image_id uuid references public.product_images(id) on delete set null;
alter table public.products add column option_label_1 text, add column option_label_2 text;
create unique index variant_options_unique on public.product_variants
 (product_id,lower(btrim(coalesce(color,''))),lower(btrim(coalesce(size,''))))
 where nullif(btrim(color),'') is not null or nullif(btrim(size),'') is not null;

create function public.check_variant_image() returns trigger language plpgsql set search_path='' as $$
begin
 if new.image_id is not null and not exists(
 select 1 from public.product_images where product_id=new.product_id and id=new.image_id
 ) then raise exception 'Ảnh không thuộc sản phẩm'; end if;
 return new;
end $$;
create trigger check_variant_image before insert or update of image_id,product_id on public.product_variants
 for each row execute function public.check_variant_image();

alter table public.cart_items add column product_variant_id uuid references public.product_variants(id);
alter table public.order_items add column product_variant_id uuid references public.product_variants(id),
 add column variant_snapshot jsonb;
update public.cart_items c set product_variant_id=v.id from public.product_variants v
 where v.product_id=c.product_id and v.name=c.variant_id;
update public.order_items o set product_variant_id=v.id from public.product_variants v
 where v.product_id=o.product_id and v.name=o.variant;
-- Fail the transaction if any existing line cannot be mapped; never discard a line.
alter table public.cart_items alter column product_variant_id set not null;
alter table public.order_items alter column product_variant_id set not null;
create unique index cart_owner_variant_unique on public.cart_items(user_id,product_variant_id);
create index order_items_variant_lookup on public.order_items(product_variant_id);

create function public.link_sale_variant() returns trigger language plpgsql set search_path='' as $$
declare v public.product_variants%rowtype; legacy text;
begin
 if tg_table_name='cart_items' then legacy:=new.variant_id; else legacy:=new.variant; end if;
 select * into v from public.product_variants
 where product_id=new.product_id and name=legacy for share;
 if not found or not v.is_sellable or
 (new.product_variant_id is not null and new.product_variant_id<>v.id) then
   raise exception 'Phân loại không còn bán hoặc không khớp sản phẩm' using errcode='P0001';
 end if;
 new.product_variant_id:=v.id;
 if tg_table_name='order_items' then
   new.variant_snapshot:=jsonb_build_object('name',v.name,'sku',v.sku,'color',v.color,'size',v.size);
   new.image_snapshot:=coalesce((select url from public.product_images where id=v.image_id),new.image_snapshot);
 end if;
 return new;
end $$;
create trigger link_cart_variant before insert or update of product_id,variant_id,product_variant_id,quantity on public.cart_items
 for each row execute function public.link_sale_variant();
create trigger link_order_variant before insert on public.order_items
 for each row execute function public.link_sale_variant();

-- Serialize per-user edits and lock in the same order as checkout. Merge only after stock checks.
create function public.switch_cart_variant(p_user uuid,p_line uuid,p_target uuid,p_qty integer)
returns void language plpgsql set search_path='' as $$
declare src public.cart_items%rowtype; dst public.cart_items%rowtype; v public.product_variants%rowtype;
begin
 perform id from public.cart_items where user_id=p_user order by id for update;
 select * into src from public.cart_items where user_id=p_user and id=p_line;
 if not found or p_qty is null or p_qty<1 then raise exception 'Dòng giỏ hàng không hợp lệ'; end if;
 select * into v from public.product_variants where id=p_target and product_id=src.product_id and is_sellable for update;
 if not found or not exists(select 1 from public.products where id=src.product_id and status='active') then
 raise exception 'Phân loại không còn bán'; end if;
 select * into dst from public.cart_items where user_id=p_user and product_variant_id=p_target and id<>p_line;
 if p_qty::bigint+coalesce(dst.quantity,0)>v.stock then raise exception 'Số lượng vượt quá tồn kho'; end if;
 if dst.id is null then
 update public.cart_items set product_variant_id=v.id,variant_id=v.name,quantity=p_qty,updated_at=now() where id=src.id;
 else
 update public.cart_items set quantity=quantity+p_qty,updated_at=now() where id=dst.id;
 delete from public.cart_items where id=src.id;
 end if;
end $$;
revoke execute on function public.switch_cart_variant(uuid,uuid,uuid,integer) from public,anon,authenticated;
grant execute on function public.switch_cart_variant(uuid,uuid,uuid,integer) to service_role;
revoke execute on function public.link_sale_variant(), public.check_variant_image() from public,anon,authenticated;
