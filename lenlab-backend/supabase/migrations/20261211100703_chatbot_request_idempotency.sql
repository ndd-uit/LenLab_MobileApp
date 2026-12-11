-- Backend-only receipts. Custom Nest JWT ownership is checked before passing user_id.
create table public.chatbot_requests (
  user_id uuid not null references public.users(id) on delete cascade,
  request_id uuid not null,
  message text not null check (char_length(message) between 1 and 2000),
  state text not null default 'processing' check (state in ('processing', 'completed')),
  owner_id uuid,
  lease_expires_at timestamptz not null,
  response jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, request_id),
  constraint chatbot_receipt_state check (
    (state = 'processing' and response is null) or
    (state = 'completed' and response is not null and jsonb_typeof(response) = 'object')
  )
);
alter table public.chatbot_requests enable row level security;
revoke all on table public.chatbot_requests from public, anon, authenticated;
grant select, insert, update, delete on public.chatbot_requests to service_role;

create function public.claim_chatbot_request(p_user_id uuid, p_request_id uuid, p_message text, p_owner_id uuid)
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare
  receipt public.chatbot_requests%rowtype;
begin
  if p_user_id is null or p_request_id is null or p_owner_id is null or
     p_message is null or char_length(btrim(p_message)) not between 1 and 2000 then
    raise exception 'Invalid chatbot request';
  end if;
  insert into public.chatbot_requests(user_id, request_id, message, owner_id, lease_expires_at)
    values (p_user_id, p_request_id, p_message, p_owner_id, clock_timestamp() + interval '60 seconds')
    on conflict (user_id, request_id) do nothing;
  select * into strict receipt from public.chatbot_requests
    where user_id = p_user_id and request_id = p_request_id for update;
  if receipt.message <> p_message then
    return jsonb_build_object('status', 'conflict');
  end if;
  if receipt.state = 'completed' then
    return jsonb_build_object('status', 'completed', 'response', receipt.response);
  end if;
  if receipt.owner_id is distinct from p_owner_id and receipt.lease_expires_at > clock_timestamp() then
    return jsonb_build_object('status', 'pending');
  end if;
  update public.chatbot_requests set owner_id = p_owner_id,
    lease_expires_at = clock_timestamp() + interval '60 seconds', updated_at = clock_timestamp()
    where user_id = p_user_id and request_id = p_request_id;
  return jsonb_build_object('status', 'claimed');
end;
$$;

create function public.release_chatbot_request(p_user_id uuid, p_request_id uuid, p_owner_id uuid)
returns void language sql security invoker set search_path = '' as $$
  update public.chatbot_requests set owner_id = null,
    lease_expires_at = '-infinity'::timestamptz, updated_at = clock_timestamp()
    where user_id = p_user_id and request_id = p_request_id
      and state = 'processing' and owner_id = p_owner_id;
$$;

-- Save both messages and the reply receipt in ONE transaction. A lost response cannot
-- leave committed messages without a replayable receipt.
create function public.complete_chatbot_request(
  p_user_id uuid, p_request_id uuid, p_owner_id uuid, p_reply text,
  p_product_ids uuid[], p_products jsonb, p_source text
) returns jsonb language plpgsql security invoker set search_path = '' as $$
declare
  receipt public.chatbot_requests%rowtype;
  question_row public.chat_messages%rowtype;
  answer_row public.chat_messages%rowtype;
  result jsonb;
  sent_at timestamptz := clock_timestamp();
begin
  select * into strict receipt from public.chatbot_requests
    where user_id = p_user_id and request_id = p_request_id for update;
  if receipt.state = 'completed' then return receipt.response; end if;
  if p_owner_id is null or receipt.owner_id is distinct from p_owner_id then raise exception 'Chatbot lease changed'; end if;
  if p_reply is null or btrim(p_reply) = '' or p_product_ids is null or cardinality(p_product_ids) > 3
    or p_products is null or jsonb_typeof(p_products) <> 'array'
    or jsonb_array_length(p_products) <> cardinality(p_product_ids)
    or p_source is null or p_source not in ('faq', 'gemini') then
    raise exception 'Invalid chatbot answer';
  end if;
  insert into public.chat_messages(user_id, sender_type, content, product_ids, created_at)
    values(p_user_id, 'user', receipt.message, '{}', sent_at) returning * into question_row;
  insert into public.chat_messages(user_id, sender_type, content, product_ids, created_at)
    values(p_user_id, 'bot', p_reply, p_product_ids, sent_at + interval '1 microsecond') returning * into answer_row;
  result := jsonb_build_object(
    'reply', p_reply, 'products', p_products, 'sender', 'bot', 'source', p_source,
    'timestamp', answer_row.created_at,
    'messages', jsonb_build_array(
      jsonb_build_object('id', question_row.id, 'sender_type', 'user', 'content', question_row.content,
        'product_ids', question_row.product_ids, 'created_at', question_row.created_at, 'products', '[]'::jsonb),
      jsonb_build_object('id', answer_row.id, 'sender_type', 'bot', 'content', answer_row.content,
        'product_ids', answer_row.product_ids, 'created_at', answer_row.created_at, 'products', p_products)
    )
  );
  update public.chatbot_requests set state = 'completed', response = result,
    owner_id = null, updated_at = clock_timestamp()
    where user_id = p_user_id and request_id = p_request_id;
  return result;
end;
$$;

revoke execute on function public.claim_chatbot_request(uuid, uuid, text, uuid) from public, anon, authenticated;
revoke execute on function public.release_chatbot_request(uuid, uuid, uuid) from public, anon, authenticated;
revoke execute on function public.complete_chatbot_request(uuid, uuid, uuid, text, uuid[], jsonb, text) from public, anon, authenticated;
grant execute on function public.claim_chatbot_request(uuid, uuid, text, uuid) to service_role;
grant execute on function public.release_chatbot_request(uuid, uuid, uuid) to service_role;
grant execute on function public.complete_chatbot_request(uuid, uuid, uuid, text, uuid[], jsonb, text) to service_role;
