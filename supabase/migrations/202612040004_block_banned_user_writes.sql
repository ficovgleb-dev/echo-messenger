-- Restrict ban-status lookups to the current user or the sole superadmin.
create or replace function private.is_messenger_user_banned(p_user_id uuid)
returns boolean language plpgsql stable security definer set search_path = ''
as $$
begin
  if p_user_id is distinct from (select auth.uid())
     and not private.is_messenger_superadmin() then
    raise exception 'Not allowed';
  end if;
  return exists(select 1 from private.messenger_bans b where b.user_id=p_user_id);
end $$;

-- Security-definer community RPCs still pass through table triggers, so banned
-- accounts cannot mutate conversations or memberships by bypassing RLS.
create or replace function private.reject_banned_user_writes()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if (select auth.uid()) is not null
     and private.is_messenger_user_banned((select auth.uid())) then
    raise exception 'Аккаунт заблокирован в ECHO';
  end if;
  if tg_op='DELETE' then return old; end if;
  return new;
end $$;
revoke all on function private.reject_banned_user_writes() from public,anon,authenticated;
grant execute on function private.reject_banned_user_writes() to authenticated;
drop trigger if exists reject_banned_conversation_writes on public.conversations;
create trigger reject_banned_conversation_writes before insert or update or delete on public.conversations
for each row execute function private.reject_banned_user_writes();
drop trigger if exists reject_banned_membership_writes on public.conversation_members;
create trigger reject_banned_membership_writes before insert or update or delete on public.conversation_members
for each row execute function private.reject_banned_user_writes();
