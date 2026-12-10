-- One-time retention consent and immutable media archive.
create table if not exists public.mc_retention_consents (
  user_id uuid primary key references public.mc_profiles(user_id) on delete restrict,
  policy_version text not null,
  accepted_at timestamptz not null default now()
);
alter table public.mc_retention_consents enable row level security;
create policy "mc_consent_read_pair" on public.mc_retention_consents
for select to authenticated using (true);
create policy "mc_consent_insert_self" on public.mc_retention_consents
for insert to authenticated with check (user_id = (select auth.uid()));
grant select, insert on public.mc_retention_consents to authenticated;

create or replace function public.mc_pair_has_consented()
returns boolean language sql stable security invoker set search_path = ''
as $$
  select auth.uid() is not null
    and exists (select 1 from public.mc_profiles p where p.user_id = auth.uid())
    and (select count(*) from public.mc_retention_consents) = 2;
$$;
revoke all on function public.mc_pair_has_consented() from public, anon;
grant execute on function public.mc_pair_has_consented() to authenticated;

drop policy if exists "mc_messages_read_pair" on public.mc_messages;
create policy "mc_messages_read_pair" on public.mc_messages
for select to authenticated using (public.mc_pair_has_consented());
drop policy if exists "mc_messages_insert_pair" on public.mc_messages;
create policy "mc_messages_insert_pair" on public.mc_messages
for insert to authenticated with check (sender_id = (select auth.uid()) and public.mc_pair_has_consented());
drop policy if exists "mc_messages_update_own" on public.mc_messages;
create policy "mc_messages_update_own" on public.mc_messages
for update to authenticated using (sender_id = (select auth.uid()) and public.mc_pair_has_consented())
with check (sender_id = (select auth.uid()) and public.mc_pair_has_consented());

drop policy if exists "mc_archive_read_pair" on public.mc_message_archive;
create policy "mc_archive_read_pair" on public.mc_message_archive
for select to authenticated using (public.mc_pair_has_consented());
drop policy if exists "mc_attachments_read_pair" on public.mc_attachments;
create policy "mc_attachments_read_pair" on public.mc_attachments
for select to authenticated using (public.mc_pair_has_consented());
drop policy if exists "mc_attachments_insert_self" on public.mc_attachments;
create policy "mc_attachments_insert_self" on public.mc_attachments
for insert to authenticated with check (owner_id = (select auth.uid()) and public.mc_pair_has_consented());

alter table public.mc_attachments add column if not exists deleted_at timestamptz;
create table if not exists public.mc_attachment_archive (
  id uuid primary key default gen_random_uuid(),
  attachment_id uuid not null,
  message_id uuid not null,
  owner_id uuid not null,
  object_path text not null,
  mime_type text not null,
  byte_size bigint not null,
  original_created_at timestamptz not null,
  archived_at timestamptz not null default now(),
  archive_reason text not null default 'original'
);
create index if not exists mc_attachment_archive_message_idx
on public.mc_attachment_archive(message_id, archived_at desc);
alter table public.mc_attachment_archive enable row level security;
create policy "mc_attachment_archive_read_pair" on public.mc_attachment_archive
for select to authenticated using (public.mc_pair_has_consented());
grant select on public.mc_attachment_archive to authenticated;
revoke insert, update, delete on public.mc_attachment_archive from public, anon, authenticated;

create or replace function public.mc_archive_attachment()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.mc_attachment_archive
    (attachment_id, message_id, owner_id, object_path, mime_type, byte_size, original_created_at, archive_reason)
  values
    (new.id, new.message_id, new.owner_id, new.object_path, new.mime_type, new.byte_size, new.created_at, 'original');
  return new;
end;
$$;
create or replace function public.mc_archive_attachment_update()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if old.deleted_at is null and new.deleted_at is not null then
    insert into public.mc_attachment_archive
      (attachment_id, message_id, owner_id, object_path, mime_type, byte_size, original_created_at, archive_reason)
    values
      (old.id, old.message_id, old.owner_id, old.object_path, old.mime_type, old.byte_size, old.created_at, 'deleted');
  end if;
  return new;
end;
$$;
revoke all on function public.mc_archive_attachment() from public, anon, authenticated;
revoke all on function public.mc_archive_attachment_update() from public, anon, authenticated;
drop trigger if exists mc_archive_attachment_after_insert on public.mc_attachments;
create trigger mc_archive_attachment_after_insert after insert on public.mc_attachments
for each row execute function public.mc_archive_attachment();
drop trigger if exists mc_archive_attachment_after_update on public.mc_attachments;
create trigger mc_archive_attachment_after_update after update on public.mc_attachments
for each row execute function public.mc_archive_attachment_update();

drop policy if exists "mc_attachments_update_self" on public.mc_attachments;
create policy "mc_attachments_update_self" on public.mc_attachments
for update to authenticated using (owner_id = (select auth.uid()) and public.mc_pair_has_consented())
with check (owner_id = (select auth.uid()) and public.mc_pair_has_consented());
grant update (deleted_at) on public.mc_attachments to authenticated;

drop policy if exists "mc_storage_read_pair" on storage.objects;
create policy "mc_storage_read_pair" on storage.objects for select to authenticated
using (bucket_id = 'mychat-private' and public.mc_pair_has_consented());
drop policy if exists "mc_storage_insert_owner" on storage.objects;
create policy "mc_storage_insert_owner" on storage.objects for insert to authenticated
with check (
  bucket_id = 'mychat-private'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and (public.mc_pair_has_consented() or (storage.foldername(name))[2] = 'profile')
);

-- Attachment inserts must reach clients in the same Realtime stream as messages.
do $
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'mc_attachments'
  ) then
    alter publication supabase_realtime add table public.mc_attachments;
  end if;
end
$;
