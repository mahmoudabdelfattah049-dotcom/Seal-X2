-- Keep the privileged recovery implementation outside the exposed Data API schema.
grant usage on schema mychat_private to authenticated;

create or replace function mychat_private.mc_recover_invite(p_code text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_invite_id smallint;
  v_old_uid uuid;
  v_pepper bytea;
  v_attempts integer;
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  if coalesce(auth.jwt() ->> 'is_anonymous','false') <> 'true' then
    raise exception 'Recovery requires a fresh anonymous session';
  end if;
  if char_length(coalesce(p_code,'')) <> 12 or p_code !~ '^[0-9]{12}$' then
    raise exception 'Invalid account code';
  end if;
  delete from mychat_private.mc_recovery_attempts where attempted_at < now() - interval '1 hour';
  select count(*) into v_attempts from mychat_private.mc_recovery_attempts where user_id = v_uid;
  if v_attempts >= 10 then raise exception 'Too many recovery attempts; try again later'; end if;
  insert into mychat_private.mc_recovery_attempts(user_id) values (v_uid);
  select pepper into v_pepper from public.mc_invite_pepper where singleton = true;
  if v_pepper is null then raise exception 'Recovery service is not configured'; end if;
  select id, claimed_by into v_invite_id, v_old_uid
    from public.mc_invite_codes
    where code_hash = extensions.digest(convert_to(p_code,'UTF8') || v_pepper, 'sha256');
  if v_invite_id is null or v_old_uid is null then return false; end if;
  if v_old_uid = v_uid then return true; end if;
  update public.mc_profiles set user_id = v_uid
    where invite_id = v_invite_id and user_id = v_old_uid;
  if not found then return false; end if;
  update public.mc_invite_codes set claimed_by = v_uid
    where id = v_invite_id and claimed_by = v_old_uid;
  return true;
end;
$$;
revoke all on function mychat_private.mc_recover_invite(text) from public, anon;
grant execute on function mychat_private.mc_recover_invite(text) to authenticated;

create or replace function public.mc_recover_invite(p_code text)
returns boolean language sql security invoker set search_path = ''
as $$ select mychat_private.mc_recover_invite(p_code); $$;
revoke all on function public.mc_recover_invite(text) from public, anon;
grant execute on function public.mc_recover_invite(text) to authenticated;
