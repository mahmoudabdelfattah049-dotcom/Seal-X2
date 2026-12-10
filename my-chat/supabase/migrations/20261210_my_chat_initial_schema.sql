-- My Chat ❤️ isolated database objects. Does not touch SEAL X1 legacy objects or SEAL X2 data.
create extension if not exists pgcrypto with schema extensions;

create table if not exists public.mc_invite_codes (
  id smallint generated always as identity primary key,
  code_hash bytea not null unique,
  claimed_by uuid unique references auth.users(id) on delete restrict,
  claimed_at timestamptz
);
-- Invite digests are provisioned separately using a private database pepper; never commit invite codes or digests to source control.
create table if not exists public.mc_invite_pepper (
  singleton boolean primary key default true check (singleton = true),
  pepper bytea not null
);
alter table public.mc_invite_pepper enable row level security;
revoke all on public.mc_invite_pepper from public, anon, authenticated;
insert into public.mc_invite_pepper(singleton, pepper)
values (true, extensions.gen_random_bytes(32))
on conflict (singleton) do nothing;

create table if not exists public.mc_profiles (
  user_id uuid primary key references auth.users(id) on delete restrict,
  invite_id smallint not null unique references public.mc_invite_codes(id),
  username text not null check (char_length(username) between 2 and 32),
  avatar_path text,
  created_at timestamptz not null default now()
);

create table if not exists public.mc_messages (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references public.mc_profiles(user_id),
  body text,
  message_type text not null default 'text'
    check (message_type in ('text','image','video','audio','document','system')),
  reply_to uuid references public.mc_messages(id) on delete set null,
  edited_at timestamptz,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  check (body is not null or message_type <> 'text')
);
create index if not exists mc_messages_created_idx on public.mc_messages(created_at desc);
create index if not exists mc_messages_sender_idx on public.mc_messages(sender_id, created_at desc);

create table if not exists public.mc_message_archive (
  id uuid primary key default gen_random_uuid(),
  message_id uuid not null,
  sender_id uuid not null,
  body text,
  message_type text not null,
  reply_to uuid,
  original_created_at timestamptz not null,
  archived_at timestamptz not null default now(),
  archive_reason text not null default 'original'
);
create index if not exists mc_message_archive_message_idx on public.mc_message_archive(message_id, archived_at desc);

create table if not exists public.mc_attachments (
  id uuid primary key default gen_random_uuid(),
  message_id uuid not null references public.mc_messages(id) on delete restrict,
  owner_id uuid not null references public.mc_profiles(user_id),
  object_path text not null unique,
  mime_type text not null,
  byte_size bigint not null check (byte_size >= 0),
  created_at timestamptz not null default now()
);
create table if not exists public.mc_reactions (
  message_id uuid not null references public.mc_messages(id) on delete cascade,
  user_id uuid not null references public.mc_profiles(user_id),
  emoji text not null check (char_length(emoji) <= 16),
  created_at timestamptz not null default now(),
  primary key (message_id, user_id, emoji)
);
create table if not exists public.mc_message_receipts (
  message_id uuid not null references public.mc_messages(id) on delete cascade,
  user_id uuid not null references public.mc_profiles(user_id),
  delivered_at timestamptz,
  read_at timestamptz,
  primary key (message_id, user_id)
);

create or replace function public.mc_archive_message()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.mc_message_archive
    (message_id, sender_id, body, message_type, reply_to, original_created_at, archive_reason)
  values (new.id, new.sender_id, new.body, new.message_type, new.reply_to, new.created_at, 'original');
  return new;
end;
$$;
drop trigger if exists mc_archive_after_insert on public.mc_messages;
create trigger mc_archive_after_insert after insert on public.mc_messages
for each row execute function public.mc_archive_message();

create or replace function public.mc_archive_message_update()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if old.body is distinct from new.body
     or old.message_type is distinct from new.message_type
     or (old.deleted_at is null and new.deleted_at is not null) then
    insert into public.mc_message_archive
      (message_id, sender_id, body, message_type, reply_to, original_created_at, archive_reason)
    values (old.id, old.sender_id, old.body, old.message_type, old.reply_to, old.created_at,
      case when old.deleted_at is null and new.deleted_at is not null then 'deleted' else 'edited' end);
  end if;
  return new;
end;
$$;
drop trigger if exists mc_archive_before_update on public.mc_messages;
create trigger mc_archive_before_update after update on public.mc_messages
for each row execute function public.mc_archive_message_update();

create or replace function public.mc_claim_invite(p_code text, p_username text, p_avatar_path text default null)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_invite_id smallint;
  v_pepper bytea;
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  if coalesce(auth.jwt() ->> 'is_anonymous','false') <> 'true' then
    raise exception 'Invite claim is only for a fresh anonymous session';
  end if;
  if char_length(coalesce(p_code,'')) <> 12 or p_code !~ '^[0-9]{12}$' then
    raise exception 'Invalid invite code';
  end if;
  if char_length(trim(coalesce(p_username,''))) < 2 or char_length(trim(p_username)) > 32 then
    raise exception 'Username must be 2-32 characters';
  end if;
  if p_avatar_path is not null and p_avatar_path not like v_uid::text || '/profile/%' then
    raise exception 'Invalid avatar path';
  end if;
  select pepper into v_pepper from public.mc_invite_pepper where singleton = true;
  if v_pepper is null then raise exception 'Invite service is not configured'; end if;
  update public.mc_invite_codes set claimed_by = v_uid, claimed_at = now()
  where code_hash = extensions.digest(convert_to(p_code,'UTF8') || v_pepper, 'sha256')
    and claimed_by is null
  returning id into v_invite_id;
  if v_invite_id is null then raise exception 'Invalid or already used invite code'; end if;
  insert into public.mc_profiles(user_id, invite_id, username, avatar_path)
  values (v_uid, v_invite_id, trim(p_username), p_avatar_path);
  return jsonb_build_object('user_id', v_uid, 'profile_created', true);
end;
$$;

alter table public.mc_invite_codes enable row level security;
alter table public.mc_profiles enable row level security;
alter table public.mc_messages enable row level security;
alter table public.mc_message_archive enable row level security;
alter table public.mc_attachments enable row level security;
alter table public.mc_reactions enable row level security;
alter table public.mc_message_receipts enable row level security;

create policy "mc_profiles_read_pair" on public.mc_profiles for select to authenticated using (true);
create policy "mc_profiles_update_self" on public.mc_profiles for update to authenticated
using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy "mc_messages_read_pair" on public.mc_messages for select to authenticated
using (exists (select 1 from public.mc_profiles p where p.user_id = (select auth.uid())));
create policy "mc_messages_insert_pair" on public.mc_messages for insert to authenticated
with check (sender_id = (select auth.uid()) and exists
(select 1 from public.mc_profiles p where p.user_id = (select auth.uid())));
create policy "mc_messages_update_own" on public.mc_messages for update to authenticated
using (sender_id = (select auth.uid())) with check (sender_id = (select auth.uid()));

create policy "mc_archive_read_pair" on public.mc_message_archive for select to authenticated
using (exists (select 1 from public.mc_profiles p where p.user_id = (select auth.uid())));
create policy "mc_attachments_read_pair" on public.mc_attachments for select to authenticated
using (exists (select 1 from public.mc_profiles p where p.user_id = (select auth.uid())));
create policy "mc_attachments_insert_self" on public.mc_attachments for insert to authenticated
with check (owner_id = (select auth.uid()) and exists
(select 1 from public.mc_profiles p where p.user_id = (select auth.uid())));
create policy "mc_reactions_read_pair" on public.mc_reactions for select to authenticated
using (exists (select 1 from public.mc_profiles p where p.user_id = (select auth.uid())));
create policy "mc_reactions_write_self" on public.mc_reactions for all to authenticated
using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "mc_receipts_read_pair" on public.mc_message_receipts for select to authenticated
using (exists (select 1 from public.mc_profiles p where p.user_id = (select auth.uid())));
create policy "mc_receipts_write_self" on public.mc_message_receipts for all to authenticated
using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

grant select, update on public.mc_profiles to authenticated;
grant select, insert, update on public.mc_messages to authenticated;
grant select on public.mc_message_archive to authenticated;
grant select, insert on public.mc_attachments to authenticated;
grant select, insert, delete on public.mc_reactions to authenticated;
grant select, insert, update on public.mc_message_receipts to authenticated;
grant execute on function public.mc_claim_invite(text,text,text) to authenticated;

insert into storage.buckets (id, name, public)
values ('mychat-private','mychat-private',false) on conflict (id) do nothing;
create policy "mc_storage_read_pair" on storage.objects for select to authenticated
using (bucket_id = 'mychat-private' and exists
(select 1 from public.mc_profiles p where p.user_id = (select auth.uid())));
create policy "mc_storage_insert_pair" on storage.objects for insert to authenticated
with check (bucket_id = 'mychat-private' and exists
(select 1 from public.mc_profiles p where p.user_id = (select auth.uid())));
create policy "mc_storage_update_pair" on storage.objects for update to authenticated
using (bucket_id = 'mychat-private' and exists
(select 1 from public.mc_profiles p where p.user_id = (select auth.uid())))
with check (bucket_id = 'mychat-private' and exists
(select 1 from public.mc_profiles p where p.user_id = (select auth.uid())));

alter publication supabase_realtime add table public.mc_messages;
alter publication supabase_realtime add table public.mc_reactions;
alter publication supabase_realtime add table public.mc_message_receipts;
