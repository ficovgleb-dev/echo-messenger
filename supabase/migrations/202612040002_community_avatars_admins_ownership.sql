-- ECHO: community avatar, administrator management and ownership transfer.
-- Applied to Supabase project rxkujvqysxwgyitbagml.

create or replace function private.update_community_details(p_conversation_id uuid,p_title text,p_description text,p_avatar_url text)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare v_kind text;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 select kind into v_kind from public.conversations where id=p_conversation_id;
 if v_kind is null or v_kind='direct' then raise exception 'Community not found'; end if;
 if not exists(select 1 from public.conversation_members where conversation_id=p_conversation_id and user_id=auth.uid() and role in ('owner','admin')) then raise exception 'Только администратор может изменять оформление'; end if;
 if p_title is not null and (length(trim(p_title))<2 or length(p_title)>80) then raise exception 'Название должно содержать от 2 до 80 символов'; end if;
 update public.conversations set title=coalesce(trim(p_title),title), description=coalesce(p_description,description), avatar_url=coalesce(p_avatar_url,avatar_url) where id=p_conversation_id;
end; $$;

create or replace function private.set_conversation_admin(p_conversation_id uuid,p_user_id uuid,p_make_admin boolean)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare v_role text;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if not exists(select 1 from public.conversation_members where conversation_id=p_conversation_id and user_id=auth.uid() and role='owner') then raise exception 'Только владелец может назначать администраторов'; end if;
 select role into v_role from public.conversation_members where conversation_id=p_conversation_id and user_id=p_user_id;
 if v_role is null then raise exception 'Участник не найден'; end if;
 if v_role='owner' then raise exception 'Владелец уже имеет все права'; end if;
 update public.conversation_members set role=case when p_make_admin then 'admin' else 'member' end where conversation_id=p_conversation_id and user_id=p_user_id;
end; $$;

create or replace function private.transfer_conversation_ownership(p_conversation_id uuid,p_new_owner_id uuid)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if p_new_owner_id=auth.uid() then raise exception 'Вы уже владелец'; end if;
 if not exists(select 1 from public.conversation_members where conversation_id=p_conversation_id and user_id=auth.uid() and role='owner') then raise exception 'Передать права может только владелец'; end if;
 if not exists(select 1 from public.conversation_members where conversation_id=p_conversation_id and user_id=p_new_owner_id) then raise exception 'Новый владелец должен быть участником сообщества'; end if;
 update public.conversation_members set role='admin' where conversation_id=p_conversation_id and user_id=auth.uid();
 update public.conversation_members set role='owner' where conversation_id=p_conversation_id and user_id=p_new_owner_id;
 update public.conversations set created_by=p_new_owner_id where id=p_conversation_id;
end; $$;

revoke all on function private.update_community_details(uuid,text,text,text) from public,anon;
revoke all on function private.set_conversation_admin(uuid,uuid,boolean) from public,anon;
revoke all on function private.transfer_conversation_ownership(uuid,uuid) from public,anon;
grant execute on function private.update_community_details(uuid,text,text,text) to authenticated;
grant execute on function private.set_conversation_admin(uuid,uuid,boolean) to authenticated;
grant execute on function private.transfer_conversation_ownership(uuid,uuid) to authenticated;

create or replace function public.update_community_details(p_conversation_id uuid,p_title text default null,p_description text default null,p_avatar_url text default null)
returns void language sql security invoker set search_path=public,private,pg_temp as $$ select private.update_community_details(p_conversation_id,p_title,p_description,p_avatar_url); $$;
create or replace function public.set_conversation_admin(p_conversation_id uuid,p_user_id uuid,p_make_admin boolean)
returns void language sql security invoker set search_path=public,private,pg_temp as $$ select private.set_conversation_admin(p_conversation_id,p_user_id,p_make_admin); $$;
create or replace function public.transfer_conversation_ownership(p_conversation_id uuid,p_new_owner_id uuid)
returns void language sql security invoker set search_path=public,private,pg_temp as $$ select private.transfer_conversation_ownership(p_conversation_id,p_new_owner_id); $$;

revoke all on function public.update_community_details(uuid,text,text,text) from public,anon;
revoke all on function public.set_conversation_admin(uuid,uuid,boolean) from public,anon;
revoke all on function public.transfer_conversation_ownership(uuid,uuid) from public,anon;
grant execute on function public.update_community_details(uuid,text,text,text) to authenticated;
grant execute on function public.set_conversation_admin(uuid,uuid,boolean) to authenticated;
grant execute on function public.transfer_conversation_ownership(uuid,uuid) to authenticated;
