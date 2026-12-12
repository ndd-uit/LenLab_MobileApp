-- Direct purchase is a single transaction. No cart row is read, inserted or deleted.
begin;
create function public.checkout_direct_order(
 p_user uuid,p_code text,p_name text,p_phone text,p_address text,p_method text,
 p_note text,p_variant uuid,p_quantity integer,p_price numeric
) returns jsonb language plpgsql security invoker set search_path='' as $$
declare
 v public.product_variants%rowtype;
 o public.orders%rowtype;
 amount numeric;
 shipping constant numeric := 30000;
begin
 if p_user is null or nullif(trim(p_code),'') is null or p_quantity is null or p_quantity < 1
    or p_method is null or p_method not in ('cod','bankTransfer') then
   raise exception 'Thông tin đặt hàng không hợp lệ';
 end if;
 perform pg_advisory_xact_lock(hashtextextended(p_user::text,0));
 select * into o from public.orders where user_id=p_user and order_code=p_code;
 if found then return to_jsonb(o); end if;
 select pv.* into v from public.product_variants pv
 join public.products p on p.id=pv.product_id
 where pv.id=p_variant and pv.is_sellable and p.status='active'
 and coalesce(p.type,'physical')='physical' for update of pv for share of p;
 if not found or v.stock < p_quantity then raise exception 'Phân loại không còn bán hoặc không đủ tồn kho'; end if;
 if v.price is distinct from p_price or v.price is null then raise exception 'Giá đã thay đổi. Vui lòng xem lại sản phẩm.'; end if;
 amount := v.price*p_quantity;
 insert into public.orders(user_id,order_code,recipient_name,phone,address,payment_method,shipping_fee,discount,subtotal,total_amount,status,payment_status,note,inventory_reserved)
 values(p_user,p_code,p_name,p_phone,p_address,p_method,shipping,0,amount,amount+shipping,'pending',case when p_method='cod' then 'cod' else 'pending' end,coalesce(p_note,''),true)
 returning * into o;
 update public.product_variants set stock=stock-p_quantity where id=v.id;
 insert into public.order_items(order_id,product_id,product_variant_id,variant,quantity,unit_price)
 values(o.id,v.product_id,v.id,v.name,p_quantity,v.price);
 return to_jsonb(o);
end $$;
revoke execute on function public.checkout_direct_order(uuid,text,text,text,text,text,text,uuid,integer,numeric) from public,anon,authenticated;
grant execute on function public.checkout_direct_order(uuid,text,text,text,text,text,text,uuid,integer,numeric) to service_role;
commit;
