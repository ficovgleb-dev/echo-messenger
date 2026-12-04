create or replace function private.delete_group_for_everyone(p_conversation_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_kind text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select kind into v_kind from public.conversations where id = p_conversation_id for update;
  if v_kind is null then raise exception 'Группа уже удалена или не найдена'; end if;
  if v_kind <> 'group' then raise exception 'Это действие доступно только для групп'; end if;
  if not exists (select 1 from public.conversation_members where conversation_id=p_conversation_id and user_id=auth.uid() and role='owner') then
    raise exception 'Удалить группу может только её владелец';
  end if;
  delete from public.conversations where id=p_conversation_id;
end;
$$;
revoke all on function private.delete_group_for_everyone(uuid) from public, anon, authenticated;
create or replace function public.delete_group_for_everyone(p_conversation_id uuid)
returns void language sql security invoker set search_path=public,private,pg_temp
as $$ select private.delete_group_for_everyone(p_conversation_id); $$;
revoke all on function public.delete_group_for_everyone(uuid) from public, anon;
grant execute on function public.delete_group_for_everyone(uuid) to authenticated;
