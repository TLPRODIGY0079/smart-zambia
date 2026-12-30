# Smart Zambia tour booking and payment backend

This is the next backend foundation after the destination and guide marketplace.

## What this adds

- Atomic seat reservations using a locked tour-departure row.
- A 15-minute pending-payment reservation window.
- Idempotent payment-attempt records for Bila and Instacom.
- ZMW amount storage in integer ngwee (amount_minor).
- Separate payment-channel and payment-provider fields.
- A webhook-event ledger that stores event IDs and payload digests, not raw card data.
- Server-only payment confirmation and reservation-release database functions.
- Guide assignment only after trusted payment confirmation, preferring verified and active Smart Zambia partner guides over independent guides.
- Independent-guide commission records and guide payout records.
- Opaque ticket references generated only after payment confirmation.

## Database entry points

The SQL file defines these functions in the private schema:

- public.reserve_tour_seats(...): authenticated tourist RPC wrapper; it calls the private implementation and locks capacity, creates a pending booking and creates an idempotent payment attempt.
- public.confirm_tour_payment(...): service-role-only RPC wrapper; must be called only after the provider adapter has verified the provider signature/status, transaction reference, amount, currency and merchant reference.
- public.release_tour_reservation(...): service-role-only RPC wrapper; release only after an authoritative failed/cancelled/expired result. A timeout or unknown provider result must be reconciled first.

The private schema is not intended to be exposed through the Supabase Data API. Only the three narrowly permissioned public RPC wrappers are exposed: tourists can reserve their own seats, while only the service role can confirm payments or release reservations. Browser clients must not write payment attempts, webhook events, payment status, commissions, payouts or ticket references directly.

## Provider onboarding is intentionally deferred

No Bila or Instacom merchant account, API key, webhook secret, checkout URL or provider endpoint is assumed here. The two provider adapters still need their official merchant API specifications and sandbox credentials before implementation. Never put provider secrets in browser code or commit them to Git. Store them as Supabase Edge Function secrets when accounts are ready.

The supported provider identifiers are bila and instacom. The payment-channel values are data labels only at this stage; the final provider/channel compatibility matrix must be confirmed during merchant onboarding. Mastercard support for Instacom is not assumed.

## Important limitations before this can go live

- This SQL depends on supabase/tour_marketplace_foundation.sql from the marketplace work.
- The SQL has not been applied to the connected Supabase project.
- No Edge Functions or provider API calls are included yet.
- Webhook signature formats are intentionally not guessed.
- Reservation expiry scheduling/reconciliation still needs a trusted scheduled worker.
- Only tours with a ZMW package price can be reserved by this first local-payment flow. USD-only package conversion needs an agreed exchange-rate source and policy.
- Ticket reference is an opaque identifier; a signed/short-lived QR validation endpoint is still required before operational use.
- Guide financial rates must be configured by an administrator before real payouts are enabled.
- SQL execution, concurrency tests, RLS tests, provider sandbox tests and end-to-end browser tests remain required.
- Supabase no longer automatically exposes newly created public tables through the Data API. Before any client reads are added, explicitly review Data API exposure settings and grants; keep RLS enabled and do not expose the webhook ledger to browser roles.

## Safe rollout sequence

1. Review and merge the marketplace/auth foundation branches in the intended order.
2. Apply the marketplace schema to a development database.
3. Apply this backend SQL to that development database and run concurrency, RLS and lifecycle tests.
4. Create Bila and Instacom merchant accounts close to app completion.
5. Confirm written fee schedules, channel support, settlement rules, API docs and webhook-signature rules with both providers.
6. Implement provider adapters and signed webhook verification in Supabase Edge Functions.
7. Run sandbox checkout, duplicate webhook, timeout/reconciliation, failure/release, ticket and payout tests.
8. Only then consider live credentials and production rollout, with explicit approval.
