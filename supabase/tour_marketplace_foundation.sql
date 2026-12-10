-- Smart Zambia tour marketplace foundation
-- Additive migration: does not modify existing rows or activate payment processing.
-- Apply only after review in a controlled Supabase migration workflow.

begin;

create table if not exists public.guide_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  guide_type text not null check (guide_type in ('partner', 'independent')),
  display_name text not null,
  biography text,
  specialties text[] not null default '{}',
  languages text[] not null default '{}',
  profile_image_url text,
  phone_public text,
  verification_status text not null default 'pending'
    check (verification_status in ('pending', 'verified', 'rejected', 'suspended')),
  operational_status text not null default 'inactive'
    check (operational_status in ('active', 'inactive', 'suspended')),
  average_rating numeric(3,2) not null default 0
    check (average_rating between 0 and 5),
  completed_tours integer not null default 0 check (completed_tours >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.guide_financial_settings (
  guide_user_id uuid primary key references public.guide_profiles(user_id) on delete cascade,
  partner_payout_rate numeric(7,2) not null default 0
    check (partner_payout_rate between 0 and 100),
  platform_commission_rate numeric(7,2) not null default 15
    check (platform_commission_rate between 0 and 100),
  updated_at timestamptz not null default now()
);

create table if not exists public.guide_verification_documents (
  id uuid primary key default gen_random_uuid(),
  guide_user_id uuid not null references auth.users(id) on delete cascade,
  document_type text not null,
  storage_path text not null,
  review_status text not null default 'pending'
    check (review_status in ('pending', 'approved', 'rejected')),
  reviewed_by uuid references auth.users(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.guide_destinations (
  guide_user_id uuid not null references public.guide_profiles(user_id) on delete cascade,
  destination_id uuid not null references public.destinations(id) on delete cascade,
  is_primary boolean not null default false,
  approved boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (guide_user_id, destination_id)
);

create table if not exists public.tour_packages (
  id uuid primary key default gen_random_uuid(),
  destination_id uuid not null references public.destinations(id) on delete restrict,
  title text not null,
  description text,
  duration_minutes integer check (duration_minutes is null or duration_minutes > 0),
  pricing_model text not null default 'per_person'
    check (pricing_model in ('per_person', 'per_group', 'private')),
  price_zmw numeric(12,2) check (price_zmw is null or price_zmw >= 0),
  price_usd numeric(12,2) check (price_usd is null or price_usd >= 0),
  minimum_group_size integer not null default 1 check (minimum_group_size > 0),
  maximum_group_size integer not null default 1 check (maximum_group_size > 0),
  includes text[] not null default '{}',
  is_published boolean not null default false,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (maximum_group_size >= minimum_group_size),
  check (price_zmw is not null or price_usd is not null)
);

create table if not exists public.tour_departures (
  id uuid primary key default gen_random_uuid(),
  package_id uuid not null references public.tour_packages(id) on delete cascade,
  guide_user_id uuid references public.guide_profiles(user_id) on delete set null,
  starts_at timestamptz not null,
  ends_at timestamptz,
  capacity integer not null check (capacity > 0),
  seats_reserved integer not null default 0
    check (seats_reserved >= 0 and seats_reserved <= capacity),
  status text not null default 'open'
    check (status in ('open', 'full', 'cancelled', 'completed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_at is null or ends_at > starts_at)
);

create table if not exists public.group_tours (
  id uuid primary key default gen_random_uuid(),
  departure_id uuid not null unique references public.tour_departures(id) on delete cascade,
  organizer_user_id uuid references auth.users(id) on delete set null,
  minimum_participants integer not null default 2 check (minimum_participants > 0),
  maximum_participants integer not null check (maximum_participants > 0),
  participants_count integer not null default 0 check (participants_count >= 0),
  seats_reserved integer not null default 0 check (seats_reserved >= 0),
  status text not null default 'forming'
    check (status in ('forming', 'confirmed', 'full', 'cancelled', 'completed')),
  created_at timestamptz not null default now(),
  check (maximum_participants >= minimum_participants),
  check (seats_reserved <= maximum_participants)
);

alter table public.group_tours
  add column if not exists participants_count integer not null default 0
    check (participants_count >= 0),
  add column if not exists seats_reserved integer not null default 0
    check (seats_reserved >= 0 and seats_reserved <= maximum_participants);

-- Existing bookings are preserved. New lifecycle fields separate payment from
-- confirmation, assignment, and completion.
alter table public.bookings
  add column if not exists package_id uuid references public.tour_packages(id),
  add column if not exists departure_id uuid references public.tour_departures(id),
  add column if not exists group_tour_id uuid references public.group_tours(id),
  add column if not exists booking_reference text,
  add column if not exists lifecycle_status text not null default 'legacy'
    check (lifecycle_status in ('legacy', 'pending_payment', 'confirmed', 'cancelled', 'completed', 'refunded')),
  add column if not exists assignment_status text not null default 'unassigned'
    check (assignment_status in ('unassigned', 'assigned', 'needs_admin_review')),
  add column if not exists guide_type_snapshot text
    check (guide_type_snapshot is null or guide_type_snapshot in ('partner', 'independent')),
  add column if not exists platform_commission_amount numeric(12,2) not null default 0
    check (platform_commission_amount >= 0),
  add column if not exists guide_payout_amount numeric(12,2) not null default 0
    check (guide_payout_amount >= 0),
  add column if not exists ticket_qr_payload text,
  add column if not exists seats_booked integer not null default 1
    check (seats_booked > 0);

create unique index if not exists bookings_booking_reference_uidx
  on public.bookings(booking_reference) where booking_reference is not null;
create index if not exists bookings_departure_id_idx on public.bookings(departure_id);
create index if not exists bookings_guide_id_idx on public.bookings(tour_guide_id);
create index if not exists tour_departures_schedule_idx on public.tour_departures(starts_at, status);
create index if not exists guide_destinations_destination_idx on public.guide_destinations(destination_id);

create table if not exists public.guide_payouts (
  id uuid primary key default gen_random_uuid(),
  guide_user_id uuid not null references public.guide_profiles(user_id),
  booking_id uuid not null unique references public.bookings(id),
  amount numeric(12,2) not null check (amount >= 0),
  currency text not null check (currency in ('ZMW', 'USD')),
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'paid', 'held', 'void')),
  payout_reference text,
  paid_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.platform_commissions (
  id uuid primary key default gen_random_uuid(),
  guide_user_id uuid not null references public.guide_profiles(user_id),
  booking_id uuid not null unique references public.bookings(id),
  amount numeric(12,2) not null check (amount >= 0),
  currency text not null check (currency in ('ZMW', 'USD')),
  commission_rate numeric(7,2) not null check (commission_rate between 0 and 100),
  status text not null default 'pending'
    check (status in ('pending', 'earned', 'void')),
  earned_at timestamptz,
  created_at timestamptz not null default now()
);

-- RLS: public discovery sees only approved/active guide profiles and published tours.
alter table public.guide_profiles enable row level security;
alter table public.guide_financial_settings enable row level security;
alter table public.guide_verification_documents enable row level security;
alter table public.guide_destinations enable row level security;
alter table public.tour_packages enable row level security;
alter table public.tour_departures enable row level security;
alter table public.group_tours enable row level security;
alter table public.guide_payouts enable row level security;
alter table public.platform_commissions enable row level security;

drop policy if exists guide_profiles_public_read on public.guide_profiles;
create policy guide_profiles_public_read on public.guide_profiles
  for select to anon, authenticated
  using (verification_status = 'verified' and operational_status = 'active');

drop policy if exists guide_profiles_owner_read on public.guide_profiles;
create policy guide_profiles_owner_read on public.guide_profiles
  for select to authenticated
  using (user_id = (select auth.uid()) or private.has_app_role('admin'));

drop policy if exists guide_profiles_owner_update on public.guide_profiles;
drop policy if exists guide_profiles_admin_update on public.guide_profiles;
create policy guide_profiles_admin_update on public.guide_profiles
  for update to authenticated
  using (private.has_app_role('admin'))
  with check (private.has_app_role('admin'));

drop policy if exists guide_profiles_admin_insert on public.guide_profiles;
create policy guide_profiles_admin_insert on public.guide_profiles
  for insert to authenticated
  with check (private.has_app_role('admin'));

drop policy if exists guide_financial_owner_admin_read on public.guide_financial_settings;
create policy guide_financial_owner_admin_read on public.guide_financial_settings
  for select to authenticated
  using (guide_user_id = (select auth.uid()) or private.has_app_role('admin'));

drop policy if exists guide_financial_admin_insert on public.guide_financial_settings;
create policy guide_financial_admin_insert on public.guide_financial_settings
  for insert to authenticated
  with check (private.has_app_role('admin'));

drop policy if exists guide_financial_admin_update on public.guide_financial_settings;
create policy guide_financial_admin_update on public.guide_financial_settings
  for update to authenticated
  using (private.has_app_role('admin'))
  with check (private.has_app_role('admin'));

drop policy if exists guide_documents_owner_admin_read on public.guide_verification_documents;
create policy guide_documents_owner_admin_read on public.guide_verification_documents
  for select to authenticated
  using (guide_user_id = (select auth.uid()) or private.has_app_role('admin'));

drop policy if exists guide_documents_owner_insert on public.guide_verification_documents;
create policy guide_documents_owner_insert on public.guide_verification_documents
  for insert to authenticated
  with check (guide_user_id = (select auth.uid()));

drop policy if exists guide_documents_admin_update on public.guide_verification_documents;
create policy guide_documents_admin_update on public.guide_verification_documents
  for update to authenticated
  using (private.has_app_role('admin'))
  with check (private.has_app_role('admin'));

drop policy if exists guide_destinations_public_read on public.guide_destinations;
create policy guide_destinations_public_read on public.guide_destinations
  for select to anon, authenticated
  using (
    approved
    and exists (
      select 1 from public.guide_profiles gp
      where gp.user_id = guide_user_id
        and gp.verification_status = 'verified'
        and gp.operational_status = 'active'
    )
  );

drop policy if exists guide_destinations_owner_admin_read on public.guide_destinations;
create policy guide_destinations_owner_admin_read on public.guide_destinations
  for select to authenticated
  using (guide_user_id = (select auth.uid()) or private.has_app_role('admin'));

drop policy if exists guide_destinations_admin_write on public.guide_destinations;
create policy guide_destinations_admin_write on public.guide_destinations
  for all to authenticated
  using (private.has_app_role('admin'))
  with check (private.has_app_role('admin'));

drop policy if exists tour_packages_public_read on public.tour_packages;
create policy tour_packages_public_read on public.tour_packages
  for select to anon, authenticated using (is_published);

drop policy if exists tour_packages_admin_write on public.tour_packages;
create policy tour_packages_admin_write on public.tour_packages
  for all to authenticated
  using (private.has_app_role('admin'))
  with check (private.has_app_role('admin'));

drop policy if exists tour_departures_public_read on public.tour_departures;
create policy tour_departures_public_read on public.tour_departures
  for select to anon, authenticated
  using (
    status = 'open'
    and exists (select 1 from public.tour_packages p where p.id = package_id and p.is_published)
  );

drop policy if exists tour_departures_guide_admin_read on public.tour_departures;
create policy tour_departures_guide_admin_read on public.tour_departures
  for select to authenticated
  using (guide_user_id = (select auth.uid()) or private.has_app_role('admin'));

drop policy if exists tour_departures_admin_write on public.tour_departures;
create policy tour_departures_admin_write on public.tour_departures
  for all to authenticated
  using (private.has_app_role('admin'))
  with check (private.has_app_role('admin'));

drop policy if exists group_tours_public_read on public.group_tours;
create policy group_tours_public_read on public.group_tours
  for select to anon, authenticated
  using (status in ('forming', 'confirmed', 'full'));

drop policy if exists group_tours_admin_write on public.group_tours;
create policy group_tours_admin_write on public.group_tours
  for all to authenticated
  using (private.has_app_role('admin'))
  with check (private.has_app_role('admin'));

drop policy if exists guide_payouts_owner_admin_read on public.guide_payouts;
create policy guide_payouts_owner_admin_read on public.guide_payouts
  for select to authenticated
  using (guide_user_id = (select auth.uid()) or private.has_app_role('admin'));

drop policy if exists platform_commissions_owner_admin_read on public.platform_commissions;
create policy platform_commissions_owner_admin_read on public.platform_commissions
  for select to authenticated
  using (guide_user_id = (select auth.uid()) or private.has_app_role('admin'));

-- These ledgers and booking lifecycle fields are written by trusted server-side
-- payment/booking workflows, not directly by the browser client.
revoke insert, update, delete on public.guide_financial_settings from anon;
revoke insert, update, delete on public.guide_payouts from anon, authenticated;
revoke insert, update, delete on public.platform_commissions from anon, authenticated;


-- Administrators can review applications; applicants cannot approve themselves.
drop policy if exists guide_application_admin_update on public.tour_guide_applications;
create policy guide_application_admin_update on public.tour_guide_applications
  for update to authenticated
  using (private.has_app_role('admin'))
  with check (private.has_app_role('admin'));

-- Private verification documents and public profile photos.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('guide-avatars', 'guide-avatars', true, 5242880, array['image/jpeg','image/png','image/webp']),
  ('guide-verification-docs', 'guide-verification-docs', false, 10485760, array['application/pdf','image/jpeg','image/png'])
on conflict (id) do nothing;

drop policy if exists guide_avatars_public_read on storage.objects;
create policy guide_avatars_public_read on storage.objects
  for select to anon, authenticated
  using (bucket_id = 'guide-avatars');

drop policy if exists guide_avatars_owner_insert on storage.objects;
create policy guide_avatars_owner_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'guide-avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists guide_avatars_admin_insert on storage.objects;
create policy guide_avatars_admin_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'guide-avatars' and private.has_app_role('admin'));

drop policy if exists guide_avatars_owner_update on storage.objects;
create policy guide_avatars_owner_update on storage.objects
  for update to authenticated
  using (bucket_id = 'guide-avatars' and ((storage.foldername(name))[1] = (select auth.uid())::text or private.has_app_role('admin')))
  with check (bucket_id = 'guide-avatars' and ((storage.foldername(name))[1] = (select auth.uid())::text or private.has_app_role('admin')));

drop policy if exists guide_documents_owner_admin_read_storage on storage.objects;
create policy guide_documents_owner_admin_read_storage on storage.objects
  for select to authenticated
  using (bucket_id = 'guide-verification-docs' and ((storage.foldername(name))[1] = (select auth.uid())::text or private.has_app_role('admin')));

drop policy if exists guide_documents_owner_insert_storage on storage.objects;
create policy guide_documents_owner_insert_storage on storage.objects
  for insert to authenticated
  with check (bucket_id = 'guide-verification-docs' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists guide_documents_admin_update_storage on storage.objects;
create policy guide_documents_admin_update_storage on storage.objects
  for update to authenticated
  using (bucket_id = 'guide-verification-docs' and private.has_app_role('admin'))
  with check (bucket_id = 'guide-verification-docs' and private.has_app_role('admin'));


-- Explicit Data API grants. RLS remains the row-level authorization boundary.
grant select on public.guide_profiles to anon, authenticated;
grant insert, update on public.guide_profiles to authenticated;
grant select, insert, update on public.guide_financial_settings to authenticated;
grant select, insert, update on public.guide_verification_documents to authenticated;
grant select on public.guide_destinations to anon, authenticated;
grant insert, update, delete on public.guide_destinations to authenticated;
grant select on public.tour_packages to anon, authenticated;
grant insert, update, delete on public.tour_packages to authenticated;
grant select on public.tour_departures to anon, authenticated;
grant insert, update, delete on public.tour_departures to authenticated;
grant select on public.group_tours to anon, authenticated;
grant insert, update, delete on public.group_tours to authenticated;
grant select on public.guide_payouts, public.platform_commissions to authenticated;

commit;
