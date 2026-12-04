-- ECHO global superadmin and permanent user bans.
-- The sole global administrator is the existing profiles row for @Glebuk.
create table if not exists private.messenger_bans (
  user_id uuid primary key references auth.users(id) on delete cascade,
  banned_by uuid not null references auth.users(id),
  reason text,
  created_at timestamptz not null default now()
);
revoke all on private.messenger_bans from public, anon, authenticated;

create or replace function private.is_messenger_superadmin()
returns boolean language sql stable security definer set search_path = ''
as $$ select (select auth.uid()) = '91a9f3f4-b9a5-40aa-8c9d-a15cd8f361ca'::uuid $$;
create or replace function private.is_messenger_user_banned(p_user_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$ select exists (select 1 from private.messenger_bans b where b.user_id = p_user_id) $$;

create or replace function private.ban_messenger_user(p_username text, p_reason text default null)
returns text language plpgsql security definer set search_path = ''
as $$
declare target_id uuid;
begin
  if not private.is_messenger_superadmin() then raise exception 'Недостаточно прав'; end if;
  select p.id into target_id from public.profiles p where lower(p.username)=lower(trim(both '@' from p_username));
  if target_id is null then raise exception 'Пользователь не найден'; end if;
  if target_id = (select auth.uid()) then raise exception 'Нельзя заблокировать собственный аккаунт'; end if;
  insert into private.messenger_bans(user_id,banned_by,reason)
  values(target_id,(select auth.uid()),nullif(trim(p_reason),''))
  on conflict(user_id) do update set banned_by=excluded.banned_by, reason=excluded.reason, created_at=now();
  return 'Пользователь заблокирован навсегда';
end $$;

create or replace function private.unban_messenger_user(p_username text)
returns text language plpgsql security definer set search_path = ''
as $$
declare target_id uuid;
begin
  if not private.is_messenger_superadmin() then raise exception 'Недостаточно прав'; end if;
  select p.id into target_id from public.profiles p where lower(p.username)=lower(trim(both '@' from p_username));
  if target_id is null then raise exception 'Пользователь не найден'; end if;
  delete from private.messenger_bans where user_id=target_id;
  return 'Блокировка снята';
end $$;

create or replace function private.list_messenger_bans()
returns table(username text, reason text, banned_at timestamptz)
language plpgsql security definer set search_path = ''
as $$
begin
  if not private.is_messenger_superadmin() then raise exception 'Недостаточно прав'; end if;
  return query select p.username,b.reason,b.created_at from private.messenger_bans b
    join public.profiles p on p.id=b.user_id order by b.created_at desc;
end $$;

create or replace function public.is_messenger_superadmin()
returns boolean language sql stable security invoker set search_path = ''
as $$ select private.is_messenger_superadmin() $$;
create or replace function public.is_current_user_banned()
returns boolean language sql stable security invoker set search_path = ''
as $$ select private.is_messenger_user_banned((select auth.uid())) $$;
create or replace function public.ban_messenger_user(p_username text, p_reason text default null)
returns text language sql security invoker set search_path = ''
as $$ select private.ban_messenger_user(p_username,p_reason) $$;
create or replace function public.unban_messenger_user(p_username text)
returns text language sql security invoker set search_path = ''
as $$ select private.unban_messenger_user(p_username) $$;
create or replace function public.list_messenger_bans()
returns table(username text, reason text, banned_at timestamptz)
language sql security invoker set search_path = ''
as $$ select * from private.list_messenger_bans() $$;

revoke all on function private.is_messenger_superadmin() from public,anon,authenticated;
revoke all on function private.is_messenger_user_banned(uuid) from public,anon,authenticated;
revoke all on function private.ban_messenger_user(text,text) from public,anon,authenticated;
revoke all on function private.unban_messenger_user(text) from public,anon,authenticated;
revoke all on function private.list_messenger_bans() from public,anon,authenticated;
grant usage on schema private to authenticated;
grant execute on function private.is_messenger_superadmin() to authenticated;
grant execute on function private.is_messenger_user_banned(uuid) to authenticated;
grant execute on function private.ban_messenger_user(text,text) to authenticated;
grant execute on function private.unban_messenger_user(text) to authenticated;
grant execute on function private.list_messenger_bans() to authenticated;
revoke all on function public.is_messenger_superadmin() from public,anon;
revoke all on function public.is_current_user_banned() from public,anon;
revoke all on function public.ban_messenger_user(text,text) from public,anon;
revoke all on function public.unban_messenger_user(text) from public,anon;
revoke all on function public.list_messenger_bans() from public,anon;
grant execute on function public.is_messenger_superadmin() to authenticated;
grant execute on function public.is_current_user_banned() to authenticated;
grant execute on function public.ban_messenger_user(text,text) to authenticated;
grant execute on function public.unban_messenger_user(text) to authenticated;
grant execute on function public.list_messenger_bans() to authenticated;

drop policy if exists "Members read messages" on public.messages;
create policy "Members read messages" on public.messages for select to authenticated
using (is_conversation_member(conversation_id,auth.uid()) and not private.is_messenger_user_banned(auth.uid()));
drop policy if exists "Members send messages" on public.messages;
create policy "Members send messages" on public.messages for insert to authenticated
with check (sender_id=auth.uid() and is_conversation_member(conversation_id,auth.uid())
and not private.is_messenger_user_banned(auth.uid())
and ((exists(select 1 from public.conversations c where c.id=messages.conversation_id and c.kind<>'channel'))
or exists(select 1 from public.conversation_members cm where cm.conversation_id=messages.conversation_id and cm.user_id=auth.uid() and cm.role in ('owner','admin'))));
drop policy if exists "Authors delete own messages" on public.messages;
create policy "Authors delete own messages" on public.messages for delete to authenticated
using (sender_id=(select auth.uid()) and is_conversation_member(conversation_id,(select auth.uid())) and not private.is_messenger_user_banned((select auth.uid())));
drop policy if exists "Authors edit own messages" on public.messages;
create policy "Authors edit own messages" on public.messages for update to authenticated
using (sender_id=(select auth.uid()) and is_conversation_member(conversation_id,(select auth.uid())) and not private.is_messenger_user_banned((select auth.uid())))
with check (sender_id=(select auth.uid()) and is_conversation_member(conversation_id,(select auth.uid())) and not private.is_messenger_user_banned((select auth.uid())));
drop policy if exists "Profiles searchable" on public.profiles;
create policy "Profiles searchable" on public.profiles for select to authenticated
using (not private.is_messenger_user_banned(auth.uid()));
drop policy if exists "Users update own profile" on public.profiles;
create policy "Users update own profile" on public.profiles for update to authenticated
using (id=(select auth.uid()) and not private.is_messenger_user_banned((select auth.uid())))
with check (id=(select auth.uid()) and not private.is_messenger_user_banned((select auth.uid())));
drop policy if exists "Members and public channels see conversations" on public.conversations;
create policy "Members and public channels see conversations" on public.conversations for select to authenticated
using ((is_conversation_member(id,auth.uid()) or (kind='channel' and is_public=true)) and not private.is_messenger_user_banned(auth.uid()));
drop policy if exists "Members see conversation members" on public.conversation_members;
create policy "Members see conversation members" on public.conversation_members for select to authenticated
using (is_conversation_member(conversation_id,auth.uid()) and not private.is_messenger_user_banned(auth.uid()));
drop policy if exists "Users join public channels" on public.conversation_members;
create policy "Users join public channels" on public.conversation_members for insert to authenticated
with check (user_id=auth.uid() and not private.is_messenger_user_banned(auth.uid()) and exists(select 1 from public.conversations c where c.id=conversation_members.conversation_id and c.kind='channel' and c.is_public=true));
