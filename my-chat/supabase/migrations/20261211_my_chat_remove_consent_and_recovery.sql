-- Remove the first-run privacy-consent gate and make the 12-digit invite code a reusable recovery credential.
-- This migration only touches My Chat (mc_*) objects.

create schema if not exists mychat_private;

create or replace function public.mc_pair_has_consented()
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$
  select auth.uid() is not null
    and exists (select 1 from public.mc_profiles p where p.user_id = auth.uid())
    and (select count(*) from public.mc_profiles) = 2;
$$;
revoke all on function public.mc_pair_has_consented() from public, anon;
grant execute on function public.mc_pair_has_consented() to authenticated;

create or replace function mychat_private.mc_pair_has_consented()
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$
  select public.mc_pair_has_consented();
$$;
revoke all on function mychat_private.mc_pair_has_consented() from public, anon;
grant execute on function mychat_private.mc_pair_has_consented() to authenticated;

-- The old consent rows are no longer used by the app or access policies.
drop table if exists public.mc_retention_consents cascade;

-- Re-key related rows when an account is recovered on a new anonymous Auth session.
alter table public.mc_messages drop constraint if exists mc_messages_sender_id_fkey;
alter table public.mc_messages add constraint mc_messages_sender_id_fkey
  foreign key (sender_id) references public.mc_profiles(user_id) on update cascade;

alter table public.mc_attachments drop constraint if exists mc_attachments_owner_id_fkey;
alter table public.mc_attachments add constraint mc_attachments_owner_id_fkey
  foreign key (owner_id) references public.mc_profiles(user_id) on update cascade;

alter table public.mc_reactions drop constraint if exists mc_reactions_user_id_fkey;
alter table public.mc_reactions add constraint mc_reactions_user_id_fkey
  foreign key (user_id) references public.mc_profiles(user_id) on update cascade;

alter table public.mc_message_receipts drop constraint if exists mc_message_receipts_user_id_fkey;
alter table public.mc_message_receipts add constraint mc_message_receipts_user_id_fkey
  foreign key (user_id) references public.mc_profiles(user_id) on update cascade;

alter table public.mc_message_pins drop constraint if exists mc_message_pins_user_id_fkey;
alter table public.mc_message_pins add constraint mc_message_pins_user_id_fkey
  foreign key (user_id) references public.mc_profiles(user_id) on update cascade;

create table if not exists mychat_private.mc_recovery_attempts (
  user_id uuid not null,
  attempted_at timestamptz not null default now()
);
revoke all on mychat_private.mc_recovery_attempts from public, anon, authenticated;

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

  delete from mychat_private.mc_recovery_attempts
    where attempted_at < now() - interval '1 hour';
  select count(*) into v_attempts
    from mychat_private.mc_recovery_attempts
    where user_id = v_uid;
  if v_attempts >= 10 then raise exception 'Too many recovery attempts; try again later'; end if;
  insert into mychat_private.mc_recovery_attempts(user_id) values (v_uid);

  select pepper into v_pepper
    from public.mc_invite_pepper where singleton = true;
  if v_pepper is null then raise exception 'Recovery service is not configured'; end if;

  select id, claimed_by into v_invite_id, v_old_uid
    from public.mc_invite_codes
    where code_hash = extensions.digest(convert_to(p_code,'UTF8') || v_pepper, 'sha256');

  -- An unused code belongs to first-time registration, not account recovery.
  if v_invite_id is null or v_old_uid is null then return false; end if;
  if v_old_uid = v_uid then return true; end if;

  update public.mc_profiles
    set user_id = v_uid
    where invite_id = v_invite_id and user_id = v_old_uid;
  if not found then return false; end if;

  update public.mc_invite_codes
    set claimed_by = v_uid
    where id = v_invite_id and claimed_by = v_old_uid;

  return true;
end;
$$;
revoke all on function mychat_private.mc_recover_invite(text) from public, anon;
grant execute on function mychat_private.mc_recover_invite(text) to authenticated;

create or replace function public.mc_recover_invite(p_code text)
returns boolean
language sql
security invoker
set search_path = ''
as $ select mychat_private.mc_recover_invite(p_code); $;
revoke all on function public.mc_recover_invite(text) from public, anon;
grant execute on function public.mc_recover_invite(text) to authenticated;

-- Keep the pair-only pin policies consistent with the new account gate.
drop policy if exists mc_message_pins_read on public.mc_message_pins;
create policy mc_message_pins_read on public.mc_message_pins
for select to authenticated using (public.mc_pair_has_consented());
drop policy if exists mc_message_pins_insert_self on public.mc_message_pins;
create policy mc_message_pins_insert_self on public.mc_message_pins
for insert to authenticated with check (
  user_id = (select auth.uid()) and public.mc_pair_has_consented()
);
drop policy if exists mc_message_pins_delete_self on public.mc_message_pins;
create policy mc_message_pins_delete_self on public.mc_message_pins
for delete to authenticated using (
  user_id = (select auth.uid()) and public.mc_pair_has_consented()
);
