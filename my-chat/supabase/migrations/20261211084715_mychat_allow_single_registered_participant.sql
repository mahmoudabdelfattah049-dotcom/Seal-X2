-- Allow a registered My Chat participant to send and read their own private conversation
-- before the second invite code is claimed. Invite codes remain single-use and limited
-- to the two rows pre-created for this app.
create or replace function public.mc_pair_has_consented()
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$
  select auth.uid() is not null
    and exists (
      select 1
      from public.mc_profiles p
      where p.user_id = auth.uid()
    );
$$;

revoke all on function public.mc_pair_has_consented() from public, anon;
grant execute on function public.mc_pair_has_consented() to authenticated;
