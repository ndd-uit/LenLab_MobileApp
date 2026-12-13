-- Import codes are independent of legacy IDs, slugs and generated SKUs.
alter table public.products add column if not exists import_code text;
create unique index if not exists products_import_code_unique
  on public.products (lower(import_code)) where import_code is not null;

create or replace function public.admin_import_products(p_products jsonb)
returns integer language plpgsql security invoker set search_path = '' as $$
declare
  p jsonb;
  v jsonb;
  pid uuid;
  n integer := 0;
  base numeric;
  original numeric;
begin
  if jsonb_typeof(p_products) is distinct from 'array' or jsonb_array_length(p_products) not between 1 and 500 then
    raise exception 'Invalid import';
  end if;
  -- Serialize with product edits between duplicate check and INSERT.
  lock table public.products in share row exclusive mode;
  for p in select value from jsonb_array_elements(p_products) loop
    if nullif(btrim(p->>'code'),'') is null or nullif(btrim(p->>'name'),'') is null
      or coalesce(jsonb_array_length(p->'variants'),0) not between 1 and 100 then
      raise exception 'Invalid product';
    end if;
    if exists (select 1 from public.products x where
      lower(regexp_replace(btrim(x.name),'[[:space:]]+',' ','g')) =
      lower(regexp_replace(btrim(p->>'name'),'[[:space:]]+',' ','g'))
      or lower(x.id::text)=lower(p->>'code') or lower(x.slug)=lower(p->>'code'))
    then raise unique_violation using message='Product already exists'; end if;
    perform 1 from public.categories where id=(p->>'category_id')::uuid
      and status='active' and name=p->>'category' for share;
    if not found then raise exception 'Category changed'; end if;
    select min((x->>'price')::numeric) into base from jsonb_array_elements(p->'variants') x;
    select case when count(distinct coalesce(x->>'old_price',''))=1 then min((x->>'old_price')::numeric) end
      into original from jsonb_array_elements(p->'variants') x where (x->>'price')::numeric=base;
    insert into public.products(import_code,name,slug,category_id,description,detail,price,old_price,type,status,option_label_1,option_label_2)
      values(p->>'code',p->>'name',gen_random_uuid()::text,(p->>'category_id')::uuid,p->>'description',p->>'detail',base,original,'physical','hidden',p->>'label1',p->>'label2')
      returning id into pid;
    insert into public.product_images(product_id,url,is_primary,sort_order)
      select pid,url,ord=1,ord-1 from jsonb_array_elements_text(p->'images') with ordinality as urls(url,ord);
    for v in select value from jsonb_array_elements(p->'variants') loop
      if (v->>'price')::numeric <= 0 or (v->>'stock')::int < 0 then raise exception 'Invalid price or stock'; end if;
      insert into public.product_variants(product_id,name,price,old_price,stock,color,size,image_id,is_sellable)
        values(pid,v->>'name',(v->>'price')::numeric,(v->>'old_price')::numeric,(v->>'stock')::int,
               nullif(v->>'color',''),nullif(v->>'size',''),
               (select id from public.product_images where product_id=pid and url=v->>'image'),coalesce((v->>'is_sellable')::boolean,true));
    end loop;
    n:=n+1;
  end loop;
  return n;
end $$;
revoke all on function public.admin_import_products(jsonb) from public, anon, authenticated;
grant execute on function public.admin_import_products(jsonb) to service_role;
notify pgrst, 'reload schema';
