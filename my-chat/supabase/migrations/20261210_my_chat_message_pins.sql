create table if not exists public.mc_message_pins (
  message_id uuid not null references public.mc_messages(id) on delete cascade,
  user_id uuid not null references public.mc_profiles(user_id) on delete restrict,
  pinned_at timestamptz not null default now(),
  primary key (message_id, user_id)
);
alter table public.mc_message_pins enable row level security;
drop policy if exists mc_message_pins_read on public.mc_message_pins;
create policy mc_message_pins_read on public.mc_message_pins
for select to authenticated using (mychat_private.mc_pair_has_consented());
drop policy if exists mc_message_pins_insert_self on public.mc_message_pins;
create policy mc_message_pins_insert_self on public.mc_message_pins
for insert to authenticated with check (
  user_id = (select auth.uid()) and mychat_private.mc_pair_has_consented()
);
drop policy if exists mc_message_pins_delete_self on public.mc_message_pins;
create policy mc_message_pins_delete_self on public.mc_message_pins
for delete to authenticated using (
  user_id = (select auth.uid()) and mychat_private.mc_pair_has_consented()
);
grant select, insert, delete on public.mc_message_pins to authenticated;