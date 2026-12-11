-- Smart Zambia: atomic tour reservations and payment ledger foundation
-- Depends on supabase/tour_marketplace_foundation.sql.
-- This file is source-only until reviewed and deliberately applied to a non-production
-- database. It does not connect to Bila or Instacom and cannot charge a customer.

begin;

-- Keep the existing legacy payment method values while allowing the checkout channels
-- supported by the future Bila / Instacom adapters.
alter table public.bookings
  drop constraint if exists bookings_payment_method_check;
alter table public.bookings
  add constraint bookings_payment_method_check
  check (payment_method in (
    'stripe', 'mtn_mobile_money', 'airtel_money',
    'zamtel_money', 'visa', 'mastercard', 'zed_mobile'
  ));

-- A booking is not confirmed merely because a reservation row exists.
alter table public.bookings
  drop constraint if exists bookings_booking_status_check;
alter table public.bookings
  add constraint bookings_booking_status_check
  check (booking_status in ('pending_payment', 'confirmed', 'cancelled', 'completed'));

alter table public.bookings
  add column if not exists reservation_expires_at timestamptz,
  add column if not exists ticket_reference text;

create unique index if not exists bookings_ticket_reference_uidx
  on public.bookings(ticket_reference)
  where ticket_reference is not null;

create table if not exists public.tour_payment_attempts (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null references public.bookings(id) on delete restrict,
  provider text not null check (provider in ('bila', 'instacom')),
  payment_channel text not null check (payment_channel in (
    'mtn_mobile_money', 'airtel_money', 'zamtel_money',
    'visa', 'mastercard', 'zed_mobile'
  )),
  amount_minor bigint not null check (amount_minor > 0),
  currency text not null default 'ZMW' check (currency = 'ZMW'),
  idempotency_key text not null,
  provider_transaction_id text,
  provider_checkout_reference text,
  status text not null default 'pending' check (status in (
    'pending', 'processing', 'succeeded', 'failed',
    'cancelled', 'expired', 'refunded', 'partially_refunded'
  )),
  failure_code text,
  failure_message text,
  safe_metadata jsonb not null default '{}'::jsonb,
  expires_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (provider, idempotency_key)
);

create unique index if not exists tour_payment_provider_transaction_uidx
  on public.tour_payment_attempts(provider, provider_transaction_id)
  where provider_transaction_id is not null;

create unique index if not exists tour_payment_provider_checkout_reference_uidx
  on public.tour_payment_attempts(provider, provider_checkout_reference)
  where provider_checkout_reference is not null;

create index if not exists tour_payment_attempts_booking_idx
  on public.tour_payment_attempts(booking_id, created_at desc);

-- Store only a payload digest and processing metadata, never raw card data or secrets.
create table if not exists public.tour_payment_webhook_events (
  id uuid primary key default gen_random_uuid(),
  provider text not null check (provider in ('bila', 'instacom')),
  provider_event_id text not null,
  payload_sha256 text not null,
  signature_verified boolean not null default false,
  processing_status text not null default 'received'
    check (processing_status in ('received', 'processed', 'ignored', 'failed')),
  received_at timestamptz not null default now(),
  processed_at timestamptz,
  failure_code text,
  unique (provider, provider_event_id)
);

alter table public.tour_payment_attempts enable row level security;
alter table public.tour_payment_webhook_events enable row level security;

drop policy if exists tour_payment_attempts_owner_admin_read on public.tour_payment_attempts;
create policy tour_payment_attempts_owner_admin_read
  on public.tour_payment_attempts
  for select to authenticated
  using (
    exists (
      select 1 from public.bookings b
      where b.id = booking_id
        and (b.user_id = (select auth.uid()) or private.has_app_role('admin'))
    )
  );

-- No browser role can create or mutate payment attempts or webhook records.
revoke all on public.tour_payment_attempts from anon, authenticated;
grant select on public.tour_payment_attempts to authenticated;
revoke all on public.tour_payment_webhook_events from anon, authenticated, service_role;
grant select, insert, update on public.tour_payment_webhook_events to service_role;
revoke insert, update, delete on public.tour_payment_attempts from anon, authenticated;

-- Atomic reservation: lock the departure row, validate capacity, reserve seats,
-- create a pending booking, and create one idempotent payment attempt.
create or replace function private.reserve_tour_seats(
  p_package_id uuid,
  p_departure_id uuid,
  p_seats integer,
  p_provider text,
  p_payment_channel text,
  p_idempotency_key text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_departure public.tour_departures%rowtype;
  v_package public.tour_packages%rowtype;
  v_group public.group_tours%rowtype;
  v_has_group boolean := false;
  v_existing public.tour_payment_attempts%rowtype;
  v_total numeric(12,2);
  v_booking_id uuid;
  v_booking_reference text;
  v_payment_attempt_id uuid;
  v_expires_at timestamptz := now() + interval '15 minutes';
  v_guide_type text;
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;
  if p_provider is null or p_provider not in ('bila', 'instacom') then
    raise exception 'Unsupported payment provider';
  end if;
  if p_payment_channel is null or p_payment_channel not in (
    'mtn_mobile_money', 'airtel_money', 'zamtel_money',
    'visa', 'mastercard', 'zed_mobile'
  ) then
    raise exception 'Unsupported payment channel';
  end if;
  if p_seats is null or p_seats < 1 or p_seats > 20 then
    raise exception 'Select between 1 and 20 seats';
  end if;
  if p_idempotency_key is null or length(trim(p_idempotency_key)) < 12
     or length(p_idempotency_key) > 128 then
    raise exception 'A valid idempotency key is required';
  end if;

  select * into v_existing
  from public.tour_payment_attempts
  where provider = p_provider and idempotency_key = p_idempotency_key
  for update;

  if found then
    if not exists (
      select 1 from public.bookings b
      where b.id = v_existing.booking_id and b.user_id = v_user_id
    ) then
      raise exception 'Idempotency key already belongs to another customer';
    end if;
    return jsonb_build_object(
      'booking_id', v_existing.booking_id,
      'payment_attempt_id', v_existing.id,
      'status', v_existing.status,
      'amount_minor', v_existing.amount_minor,
      'currency', v_existing.currency,
      'expires_at', v_existing.expires_at
    );
  end if;

  select * into v_departure
  from public.tour_departures
  where id = p_departure_id
  for update;

  if not found or v_departure.package_id <> p_package_id then
    raise exception 'Tour departure not found';
  end if;
  if v_departure.status <> 'open' or v_departure.starts_at <= now() then
    raise exception 'This departure is no longer available';
  end if;

  select * into v_package
  from public.tour_packages
  where id = p_package_id and is_published = true;

  if not found then
    raise exception 'Tour package is not available';
  end if;
  if v_package.price_zmw is null then
    raise exception 'This tour needs a ZMW price before local online checkout can be enabled';
  end if;
  if p_seats > v_package.maximum_group_size then
    raise exception 'Seat count exceeds this tour package maximum group size';
  end if;

  if v_departure.capacity - v_departure.seats_reserved < p_seats then
    raise exception 'Not enough seats remain for this departure';
  end if;

  select * into v_group
  from public.group_tours
  where departure_id = p_departure_id
  for update;

  v_has_group := found;
  if v_has_group and v_group.maximum_participants - v_group.seats_reserved < p_seats then
    raise exception 'Not enough group-tour seats remain';
  end if;

  if v_package.pricing_model = 'per_person' then
    v_total := v_package.price_zmw * p_seats;
  else
    v_total := v_package.price_zmw;
  end if;

  if v_total <= 0 then
    raise exception 'Tour price must be greater than zero';
  end if;

  update public.tour_departures
  set seats_reserved = seats_reserved + p_seats,
      status = case when seats_reserved + p_seats >= capacity then 'full' else status end,
      updated_at = now()
  where id = p_departure_id;

  if v_has_group then
    update public.group_tours
    set seats_reserved = seats_reserved + p_seats,
        status = case
          when seats_reserved + p_seats >= maximum_participants then 'full'
          else status
        end
    where id = v_group.id;
  end if;

  select gp.guide_type into v_guide_type
  from public.guide_profiles gp
  where gp.user_id = v_departure.guide_user_id;

  v_booking_reference := 'SZ-' || upper(substr(encode(extensions.gen_random_bytes(6), 'hex'), 1, 12));

  insert into public.bookings (
    user_id, destination_id, tour_guide_id, booking_date, start_date, end_date,
    group_size, total_price, currency, payment_method, payment_status,
    booking_status, package_id, departure_id, group_tour_id, booking_reference,
    lifecycle_status, assignment_status, guide_type_snapshot, seats_booked,
    reservation_expires_at
  )
  values (
    v_user_id, v_package.destination_id, v_departure.guide_user_id,
    current_date, v_departure.starts_at::date,
    coalesce(v_departure.ends_at::date, v_departure.starts_at::date),
    p_seats, v_total, 'ZMW', p_payment_channel, 'pending',
    'pending_payment', p_package_id, p_departure_id,
    case when v_has_group then v_group.id else null end,
    v_booking_reference, 'pending_payment', 'unassigned', v_guide_type,
    p_seats, v_expires_at
  )
  returning id into v_booking_id;

  insert into public.tour_payment_attempts (
    booking_id, provider, payment_channel, amount_minor, currency,
    idempotency_key, status, expires_at
  )
  values (
    v_booking_id, p_provider, p_payment_channel,
    round(v_total * 100)::bigint, 'ZMW',
    p_idempotency_key, 'pending', v_expires_at
  )
  returning id into v_payment_attempt_id;

  return jsonb_build_object(
    'booking_id', v_booking_id,
    'booking_reference', v_booking_reference,
    'payment_attempt_id', v_payment_attempt_id,
    'status', 'pending',
    'amount_minor', round(v_total * 100)::bigint,
    'currency', 'ZMW',
    'expires_at', v_expires_at
  );
end;
$$;

-- Called only after a trusted server-side provider verification succeeds.
-- The provider webhook/verification adapter must validate signature, amount,
-- currency, merchant reference and provider transaction status before calling it.
create or replace function private.confirm_tour_payment(
  p_payment_attempt_id uuid,
  p_provider_transaction_id text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_attempt public.tour_payment_attempts%rowtype;
  v_booking public.bookings%rowtype;
  v_guide record;
  v_commission_rate numeric(7,2);
  v_partner_payout_rate numeric(7,2);
  v_commission numeric(12,2);
  v_payout numeric(12,2);
  v_ticket_reference text;
begin
  if current_setting('request.jwt.claim.role', true) is distinct from 'service_role' then
    raise exception 'Server-side payment verification is required';
  end if;
  if p_provider_transaction_id is null or length(trim(p_provider_transaction_id)) = 0 then
    raise exception 'Provider transaction reference is required';
  end if;

  select * into v_attempt
  from public.tour_payment_attempts
  where id = p_payment_attempt_id
  for update;

  if not found then
    raise exception 'Payment attempt not found';
  end if;
  if v_attempt.status = 'succeeded' then
    return jsonb_build_object('booking_id', v_attempt.booking_id, 'status', 'succeeded');
  end if;
  if v_attempt.status not in ('pending', 'processing') then
    raise exception 'Payment attempt is not payable';
  end if;

  select * into v_booking
  from public.bookings
  where id = v_attempt.booking_id
  for update;

  if not found or v_booking.payment_status <> 'pending'
     or v_booking.lifecycle_status <> 'pending_payment' then
    raise exception 'Booking is not awaiting payment';
  end if;

  -- Partner guides are preferred over independent guides. Only verified,
  -- active guides approved for this destination can be auto-assigned.
  select gp.user_id, gp.guide_type
  into v_guide
  from public.guide_profiles gp
  join public.guide_destinations gd
    on gd.guide_user_id = gp.user_id
   and gd.destination_id = v_booking.destination_id
   and gd.approved = true
  where gp.verification_status = 'verified'
    and gp.operational_status = 'active'
  order by
    case when gp.guide_type = 'partner' then 0 else 1 end,
    (gp.user_id = (select td.guide_user_id
      from public.tour_departures td where td.id = v_booking.departure_id)) desc,
    gd.is_primary desc,
    gp.created_at asc
  limit 1;

  v_ticket_reference := 'SZT-' || upper(substr(encode(extensions.gen_random_bytes(10), 'hex'), 1, 16));

  update public.tour_payment_attempts
  set status = 'succeeded',
      provider_transaction_id = p_provider_transaction_id,
      updated_at = now()
  where id = v_attempt.id;

  update public.bookings
  set payment_status = 'paid',
      paid_at = now(),
      booking_status = 'confirmed',
      lifecycle_status = 'confirmed',
      assignment_status = case when v_guide.user_id is null then 'needs_admin_review' else 'assigned' end,
      tour_guide_id = v_guide.user_id,
      guide_type_snapshot = v_guide.guide_type,
      ticket_reference = v_ticket_reference,
      ticket_qr_payload = v_ticket_reference,
      reservation_expires_at = null,
      updated_at = now()
  where id = v_booking.id;

  if v_booking.group_tour_id is not null then
    update public.group_tours
    set participants_count = participants_count + v_booking.seats_booked,
        status = case
          when seats_reserved >= maximum_participants then 'full'
          when participants_count + v_booking.seats_booked >= minimum_participants then 'confirmed'
          else status
        end
    where id = v_booking.group_tour_id;
  end if;

  if v_guide.user_id is not null then
    select
      coalesce(gfs.platform_commission_rate, 15),
      coalesce(gfs.partner_payout_rate, 0)
    into v_commission_rate, v_partner_payout_rate
    from public.guide_financial_settings gfs
    where gfs.guide_user_id = v_guide.user_id;

    v_commission_rate := coalesce(v_commission_rate, 15);
    v_partner_payout_rate := coalesce(v_partner_payout_rate, 0);

    if v_guide.guide_type = 'partner' then
      v_payout := round(v_booking.total_price * v_partner_payout_rate / 100, 2);
      update public.bookings
      set guide_payout_amount = v_payout, platform_commission_amount = 0
      where id = v_booking.id;
      insert into public.guide_payouts (
        guide_user_id, booking_id, amount, currency, status
      ) values (
        v_guide.user_id, v_booking.id, v_payout, v_booking.currency, 'pending'
      ) on conflict (booking_id) do nothing;
    else
      v_commission := round(v_booking.total_price * v_commission_rate / 100, 2);
      v_payout := v_booking.total_price - v_commission;
      update public.bookings
      set guide_payout_amount = v_payout,
          platform_commission_amount = v_commission
      where id = v_booking.id;
      insert into public.platform_commissions (
        guide_user_id, booking_id, amount, currency, commission_rate, status
      ) values (
        v_guide.user_id, v_booking.id, v_commission, v_booking.currency,
        v_commission_rate, 'pending'
      ) on conflict (booking_id) do nothing;
      insert into public.guide_payouts (
        guide_user_id, booking_id, amount, currency, status
      ) values (
        v_guide.user_id, v_booking.id, v_payout, v_booking.currency, 'pending'
      ) on conflict (booking_id) do nothing;
    end if;
  end if;

  return jsonb_build_object(
    'booking_id', v_booking.id,
    'status', 'succeeded',
    'ticket_reference', v_ticket_reference,
    'assignment_status', case when v_guide.user_id is null then 'needs_admin_review' else 'assigned' end
  );
end;
$$;

-- Release only after the provider has authoritatively reported failure,
-- cancellation or expiry. A timeout/unknown result must be reconciled first.
create or replace function private.release_tour_reservation(
  p_payment_attempt_id uuid,
  p_final_status text,
  p_failure_code text default null,
  p_failure_message text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_attempt public.tour_payment_attempts%rowtype;
  v_booking public.bookings%rowtype;
begin
  if current_setting('request.jwt.claim.role', true) is distinct from 'service_role' then
    raise exception 'Server-side payment reconciliation is required';
  end if;
  if p_final_status not in ('failed', 'cancelled', 'expired') then
    raise exception 'Invalid reservation release status';
  end if;

  select * into v_attempt
  from public.tour_payment_attempts
  where id = p_payment_attempt_id
  for update;

  if not found then
    raise exception 'Payment attempt not found';
  end if;
  if v_attempt.status = 'succeeded' then
    raise exception 'A successful payment cannot release its reservation';
  end if;
  if v_attempt.status in ('failed', 'cancelled', 'expired') then
    return;
  end if;

  select * into v_booking
  from public.bookings
  where id = v_attempt.booking_id
  for update;

  if v_booking.lifecycle_status <> 'pending_payment' then
    raise exception 'Booking is not awaiting payment';
  end if;

  update public.tour_departures
  set seats_reserved = greatest(0, seats_reserved - v_booking.seats_booked),
      status = case
        when status = 'full' and seats_reserved - v_booking.seats_booked < capacity then 'open'
        else status
      end,
      updated_at = now()
  where id = v_booking.departure_id;

  if v_booking.group_tour_id is not null then
    update public.group_tours
    set seats_reserved = greatest(0, seats_reserved - v_booking.seats_booked),
        status = case
          when status = 'full'
            and seats_reserved - v_booking.seats_booked < maximum_participants
            then case when participants_count >= minimum_participants then 'confirmed' else 'forming' end
          else status
        end
    where id = v_booking.group_tour_id;
  end if;

  update public.tour_payment_attempts
  set status = p_final_status,
      failure_code = p_failure_code,
      failure_message = left(p_failure_message, 500),
      updated_at = now()
  where id = v_attempt.id;

  update public.bookings
  set payment_status = 'failed',
      booking_status = 'cancelled',
      lifecycle_status = 'cancelled',
      reservation_expires_at = null,
      cancelled_at = now(),
      cancellation_reason = coalesce(p_failure_message, p_final_status),
      updated_at = now()
  where id = v_booking.id;
end;
$$;

-- Public RPC wrappers keep the private implementation schema unexposed.
-- These wrappers are SECURITY INVOKER; the narrowly granted private routines
-- perform the protected multi-table transaction.
create or replace function public.reserve_tour_seats(
  p_package_id uuid,
  p_departure_id uuid,
  p_seats integer,
  p_provider text,
  p_payment_channel text,
  p_idempotency_key text
)
returns jsonb
language sql
security invoker
set search_path = ''
as $
  select private.reserve_tour_seats(
    p_package_id, p_departure_id, p_seats,
    p_provider, p_payment_channel, p_idempotency_key
  );
$;

create or replace function public.confirm_tour_payment(
  p_payment_attempt_id uuid,
  p_provider_transaction_id text
)
returns jsonb
language sql
security invoker
set search_path = ''
as $
  select private.confirm_tour_payment(
    p_payment_attempt_id, p_provider_transaction_id
  );
$;

create or replace function public.release_tour_reservation(
  p_payment_attempt_id uuid,
  p_final_status text,
  p_failure_code text default null,
  p_failure_message text default null
)
returns void
language sql
security invoker
set search_path = ''
as $
  select private.release_tour_reservation(
    p_payment_attempt_id, p_final_status, p_failure_code, p_failure_message
  );
$;

-- Only authenticated tourists may reserve; payment confirmation/release is
-- callable only by the trusted server role. Keep private schema out of the API.
grant usage on schema private to authenticated, service_role;
revoke all on function private.reserve_tour_seats(uuid, uuid, integer, text, text, text) from public, anon;
grant execute on function private.reserve_tour_seats(uuid, uuid, integer, text, text, text) to authenticated;
revoke all on function private.confirm_tour_payment(uuid, text) from public, anon, authenticated;
grant execute on function private.confirm_tour_payment(uuid, text) to service_role;
revoke all on function private.release_tour_reservation(uuid, text, text, text) from public, anon, authenticated;
grant execute on function private.release_tour_reservation(uuid, text, text, text) to service_role;

commit;

revoke all on function public.reserve_tour_seats(uuid, uuid, integer, text, text, text) from public, anon;
grant execute on function public.reserve_tour_seats(uuid, uuid, integer, text, text, text) to authenticated;
revoke all on function public.confirm_tour_payment(uuid, text) from public, anon, authenticated;
grant execute on function public.confirm_tour_payment(uuid, text) to service_role;
revoke all on function public.release_tour_reservation(uuid, text, text, text) from public, anon, authenticated;
grant execute on function public.release_tour_reservation(uuid, text, text, text) to service_role;
