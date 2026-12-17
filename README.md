# Hakimi Credit Card Management

Starter project for a separate, single-admin React + Supabase application.

## Business rules included
- English UI; INR; Asia/Kolkata timezone
- Custom per-customer renewal dates
- Percentage-based commission rules
- Daily backup requirement recorded in app settings (configure actual backups separately)
- WhatsApp disabled initially
- Admin-only access using `app_metadata.role = "admin"`

## Setup
1. Create a NEW Supabase project.
2. Create your first user in Supabase Auth (Dashboard > Authentication > Users).
3. Set that user's `app_metadata` to `{"role":"admin"}` using a trusted server/admin workflow. Never let the browser set this claim.
4. Apply `supabase/migrations/202612170001_initial_schema.sql` in Supabase SQL Editor.
5. Add `.env` using `.env.example`. Use the Supabase project URL and publishable key only.
6. Install dependencies with `npm install`; run `npm run dev`.

## Important production tasks still required
- Configure daily encrypted database backups and test restoration. The setting in app_settings is a requirement flag, not a backup scheduler.
- Configure MFA enforcement and Supabase Auth policies.
- Add private Storage bucket and object policies for documents.
- Implement server-side reminder worker and schedule `generate_due_reminders` using a trusted scheduled Edge Function/pg_cron setup.
- Implement transaction/ledger posting as a single server-side database function before recording live financial activity.
- Add forms, CRUD screens, pagination, validation, reporting and tests.
- Verify the legal authorization and provider terms for each service before enabling any transaction workflow.

Never collect/store full card numbers, CVV, PIN, OTP or unnecessary Aadhaar details.

## Reporting and customer consent additions
- Apply migrations in order: `202612170001_initial_schema.sql`, then `202612170002_reports_and_consents.sql`.
- Reports support custom India-local date ranges, daily/weekly/monthly grouping, bank/card/company/type/method/status filters and summary metrics.
- Customer consent records intentionally contain no internal commission, company profit, payout or settlement fields.
- Aadhaar/PAN values are encrypted by `save-customer-consent` using AES-256-GCM and stored in a separate table with no browser-role grants. The consent UI displays only document type and last four characters.
- Before deploying the consent function, generate a 32-byte key with `openssl rand -base64 32`, then set it as `IDENTITY_ENCRYPTION_KEY_BASE64` using Supabase secrets. Deploy the function with `supabase functions deploy save-customer-consent`.
- Set `APP_ORIGIN` to your exact production domain before going live; localhost is only the development default.
- Daily backups must be configured in Supabase backup/PITR settings or an approved encrypted backup process; the app setting alone does not run backups.

## Report and consent UI
- The Reports screen supports custom date ranges, quick Today / Last 7 Days / This Month / This Year filters, daily/weekly/monthly grouping, bank/card/company/type/method/status filters, summary KPIs, card-wise performance, CSV export and print-to-PDF.
- The Consent Forms screen shows transaction amount + customer charge percentage + charge amount for non-renewal services. For renewal it shows renewal charges only. It does not show commission, company earnings, customer payout or settlement amounts.
- Aadhaar/PAN number entry is encrypted server-side with AES-256-GCM; only document type and last four characters are returned to the browser.
