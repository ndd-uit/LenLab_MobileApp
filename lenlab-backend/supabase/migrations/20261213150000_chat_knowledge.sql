create extension if not exists vector with schema extensions;

-- Search cache only. Source records are never rewritten.
create table public.chat_knowledge (
  kind text not null check (kind in ('product','faq')),
  source_id uuid not null,
  fingerprint text not null,
  model text not null,
  embedding extensions.vector(768) not null,
  indexed_at timestamptz not null default now(),
  primary key (kind,source_id)
);
alter table public.chat_knowledge enable row level security;
revoke all on public.chat_knowledge from public, anon, authenticated;
grant select,insert,update on public.chat_knowledge to service_role;

create view public.chat_sources with (security_invoker=true) as
with docs as (
  select 'product'::text kind,p.id source_id,p.name title,
    concat_ws(' ',p.name,c.name,p.description,p.detail) body
  from public.products p left join public.categories c on c.id=p.category_id
  where p.status='active' and (p.type='physical' or p.type is null)
    and exists (select 1 from public.product_variants v where v.product_id=p.id
      and v.is_sellable is not false and v.price>=0 and v.stock>0)
  union all
  select 'faq',f.id,f.question,concat_ws(' ',f.question,f.answer,array_to_string(f.keywords,' '))
  from public.faq_items f where f.is_active
), cleaned as (
  select kind,source_id,title,left(trim(regexp_replace(regexp_replace(body,'<[^>]*>',' ','g'),'[[:space:]]+',' ','g')),3000) body from docs
)
select *,md5(body) fingerprint from cleaned;
revoke all on public.chat_sources from public,anon,authenticated;
grant select on public.chat_sources to service_role;

create function public.chat_candidates(q extensions.vector(768), embedding_model text)
returns table(kind text,source_id uuid,title text,body text,similarity double precision)
language sql stable security invoker set search_path='' as $$
 select s.kind,s.source_id,s.title,s.body,
   1 - (k.embedding operator(extensions.<=>) q)
 from public.chat_sources s left join public.chat_knowledge k
 on k.kind=s.kind and k.source_id=s.source_id and k.fingerprint=s.fingerprint and k.model=embedding_model
 order by 5 desc nulls last,s.source_id
$$;
revoke execute on function public.chat_candidates(extensions.vector,text) from public,anon,authenticated;
grant execute on function public.chat_candidates(extensions.vector,text) to service_role;
