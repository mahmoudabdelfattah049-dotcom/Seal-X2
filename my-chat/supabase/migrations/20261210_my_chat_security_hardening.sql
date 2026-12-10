revoke all on function public.mc_claim_invite(text,text,text) from public, anon;
grant execute on function public.mc_claim_invite(text,text,text) to authenticated;
revoke all on function public.mc_archive_message() from public, anon, authenticated;
revoke all on function public.mc_archive_message_update() from public, anon, authenticated;
revoke all on public.mc_message_archive from public, anon, authenticated;
grant select on public.mc_message_archive to authenticated;
revoke update on public.mc_profiles from authenticated;
grant update (username, avatar_path) on public.mc_profiles to authenticated;
revoke delete on public.mc_messages from public, anon, authenticated;
revoke update, delete, insert on public.mc_message_archive from public, anon, authenticated;
drop policy if exists "mc_storage_update_pair" on storage.objects;
create policy "mc_storage_update_owner" on storage.objects for update to authenticated
using (bucket_id = 'mychat-private' and (storage.foldername(name))[1] = (select auth.uid())::text
and exists (select 1 from public.mc_profiles p where p.user_id = (select auth.uid())))
with check (bucket_id = 'mychat-private' and (storage.foldername(name))[1] = (select auth.uid())::text
and exists (select 1 from public.mc_profiles p where p.user_id = (select auth.uid())));
drop policy if exists "mc_storage_insert_pair" on storage.objects;
create policy "mc_storage_insert_owner" on storage.objects for insert to authenticated
with check (bucket_id = 'mychat-private' and (storage.foldername(name))[1] = (select auth.uid())::text
and exists (select 1 from public.mc_profiles p where p.user_id = (select auth.uid())));
