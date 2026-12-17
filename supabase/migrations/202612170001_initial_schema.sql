
-- Hakimi Credit Card Management System
-- Initial migration: admin-only, INR, custom renewal dates, percentage commissions.
-- Apply to a NEW Supabase project after creating the first Auth user.
create extension if not exists pgcrypto;

create or replace function public.is_admin()
returns boolean language sql stable
as $$
  select coalesce(auth.jwt()->'app_metadata'->>'role' = 'admin', false);
$$;

create or replace function public.set_updated_at()
returns trigger language plpgsql
as $$
begin new.updated_at = now(); return new; end;
$$;

create table public.admin_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.banks (
  id uuid primary key default gen_random_uuid(),
  bank_name text not null unique,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.customers (
  id uuid primary key default gen_random_uuid(),
  customer_code text unique,
  full_name text not null,
  mobile text not null,
  whatsapp_number text,
  alternate_mobile text,
  city text,
  district text,
  address text,
  customer_source text check (customer_source in ('walk_in','referral','other') or customer_source is null),
  referred_by uuid references public.customers(id),
  customer_status text not null default 'active'
    check (customer_status in ('active','inactive','blocked')),
  communication_consent boolean not null default false,
  consent_at timestamptz,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.customer_contacts (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.customers(id) on delete restrict,
  contact_name text,
  mobile text not null,
  relationship text,
  is_primary boolean not null default false,
  created_at timestamptz not null default now()
);

create table public.card_networks (
  id uuid primary key default gen_random_uuid(),
  network_name text not null unique,
  is_active boolean not null default true
);

create table public.customer_cards (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.customers(id) on delete restrict,
  bank_id uuid references public.banks(id),
  card_holder_name text,
  last_four text check (last_four is null or last_four ~ '^[0-9]{4}$'),
  network_id uuid references public.card_networks(id),
  card_type text check (card_type in ('credit','corporate','other') or card_type is null),
  expiry_month smallint check (expiry_month between 1 and 12 or expiry_month is null),
  expiry_year smallint check (expiry_year between 2000 and 2200 or expiry_year is null),
  card_status text not null default 'active'
    check (card_status in ('active','inactive','expired','closed')),
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.processing_companies (
  id uuid primary key default gen_random_uuid(),
  company_code text not null unique,
  company_name text not null unique,
  contact_name text,
  support_number text,
  settlement_cycle text,
  authorized_service_notes text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.commission_rules (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.processing_companies(id) on delete restrict,
  transaction_type text not null,
  commission_rate numeric(9,4) not null check (commission_rate >= 0 and commission_rate <= 100),
  effective_from date not null,
  effective_until date,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  check (effective_until is null or effective_until >= effective_from)
);
create index commission_rules_lookup_idx
  on public.commission_rules(company_id, transaction_type, effective_from desc)
  where is_active;

create table public.transactions (
  id uuid primary key default gen_random_uuid(),
  transaction_code text unique,
  customer_id uuid not null references public.customers(id) on delete restrict,
  card_id uuid references public.customer_cards(id) on delete restrict,
  company_id uuid references public.processing_companies(id) on delete restrict,
  transaction_type text not null check (transaction_type in
    ('cash_withdrawal','bank_transfer','bill_payment','renewal','charges_only','other')),
  processing_method text check (processing_method in ('swipe','qr','otp_authorized','other') or processing_method is null),
  transaction_amount numeric(14,2) not null check (transaction_amount >= 0),
  customer_charge numeric(14,2) not null default 0 check (customer_charge >= 0),
  customer_payout numeric(14,2) not null default 0 check (customer_payout >= 0),
  commission_rate numeric(9,4) not null default 0 check (commission_rate >= 0 and commission_rate <= 100),
  commission_base numeric(14,2) not null default 0 check (commission_base >= 0),
  commission_income numeric(14,2) not null default 0 check (commission_income >= 0),
  commission_included_in_customer_charge boolean not null default false,
  processing_fee numeric(14,2) not null default 0 check (processing_fee >= 0),
  other_cost numeric(14,2) not null default 0 check (other_cost >= 0),
  tax_expense numeric(14,2) not null default 0 check (tax_expense >= 0),
  gross_revenue numeric(14,2) not null default 0,
  net_profit numeric(14,2) not null default 0,
  transaction_status text not null default 'pending'
    check (transaction_status in ('pending','processing','successful','failed','reversed','refund_pending','refunded')),
  settlement_status text not null default 'pending'
    check (settlement_status in ('pending','partially_settled','settled','disputed','not_applicable')),
  reference_number text,
  transaction_at timestamptz not null default now(),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index transactions_customer_date_idx on public.transactions(customer_id, transaction_at desc);
create index transactions_date_idx on public.transactions(transaction_at desc);
create index transactions_company_idx on public.transactions(company_id);
create unique index transactions_company_reference_uidx
  on public.transactions(company_id, reference_number)
  where company_id is not null and reference_number is not null;

create table public.transaction_costs (
  id uuid primary key default gen_random_uuid(),
  transaction_id uuid not null references public.transactions(id) on delete restrict,
  cost_type text not null,
  amount numeric(14,2) not null check (amount >= 0),
  tax_amount numeric(14,2) not null default 0 check (tax_amount >= 0),
  description text,
  created_at timestamptz not null default now()
);

create table public.renewals (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.customers(id) on delete restrict,
  card_id uuid references public.customer_cards(id) on delete restrict,
  renewal_type text not null,
  last_renewal_date date,
  next_due_date date not null,
  reminder_days integer[] not null default array[8,7,3,1,0],
  renewal_status text not null default 'upcoming'
    check (renewal_status in ('upcoming','due','overdue','completed','cancelled','snoozed')),
  completed_at timestamptz,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index renewals_due_idx on public.renewals(next_due_date) where renewal_status in ('upcoming','due','overdue');

create table public.bill_due_schedules (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.customers(id) on delete restrict,
  card_id uuid not null references public.customer_cards(id) on delete restrict,
  statement_date date,
  due_date date not null,
  reported_due_amount numeric(14,2) check (reported_due_amount >= 0 or reported_due_amount is null),
  amount_verified boolean not null default false,
  payment_status text not null default 'unconfirmed'
    check (payment_status in ('unconfirmed','due','paid','partially_paid','overdue','not_applicable')),
  paid_at timestamptz,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index bill_due_date_idx on public.bill_due_schedules(due_date) where payment_status in ('unconfirmed','due','partially_paid','overdue');

create table public.reminders (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.customers(id) on delete restrict,
  renewal_id uuid references public.renewals(id) on delete restrict,
  bill_schedule_id uuid references public.bill_due_schedules(id) on delete restrict,
  reminder_type text not null check (reminder_type in ('renewal','bill_due','custom')),
  scheduled_at timestamptz not null,
  channel text not null default 'dashboard' check (channel in ('dashboard','email','whatsapp','sms')),
  reminder_status text not null default 'scheduled'
    check (reminder_status in ('scheduled','queued','sent','failed','completed','cancelled','snoozed')),
  idempotency_key text not null unique,
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  check (renewal_id is null or bill_schedule_id is null)
);
create index reminders_schedule_idx on public.reminders(scheduled_at) where reminder_status = 'scheduled';

create table public.reminder_logs (
  id uuid primary key default gen_random_uuid(),
  reminder_id uuid not null references public.reminders(id) on delete restrict,
  channel text not null,
  delivery_status text not null check (delivery_status in ('attempted','sent','delivered','failed','skipped')),
  provider_reference text,
  error_message text,
  attempted_at timestamptz not null default now()
);

create table public.settlements (
  id uuid primary key default gen_random_uuid(),
  transaction_id uuid not null references public.transactions(id) on delete restrict,
  expected_amount numeric(14,2) not null check (expected_amount >= 0),
  actual_amount numeric(14,2) check (actual_amount >= 0 or actual_amount is null),
  settlement_date date,
  reference_number text,
  settlement_status text not null default 'pending'
    check (settlement_status in ('pending','partially_settled','settled','disputed')),
  notes text,
  created_at timestamptz not null default now()
);

create table public.ledger_entries (
  id uuid primary key default gen_random_uuid(),
  transaction_id uuid references public.transactions(id) on delete restrict,
  entry_date date not null default current_date,
  account_code text not null,
  debit numeric(14,2) not null default 0 check (debit >= 0),
  credit numeric(14,2) not null default 0 check (credit >= 0),
  description text,
  posted_at timestamptz not null default now(),
  check (not (debit > 0 and credit > 0)),
  check (debit > 0 or credit > 0)
);

create table public.business_expenses (
  id uuid primary key default gen_random_uuid(),
  expense_code text unique,
  category text not null,
  amount numeric(14,2) not null check (amount > 0),
  expense_date date not null default current_date,
  payment_method text,
  reference_number text,
  notes text,
  created_at timestamptz not null default now()
);

create table public.referrals (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.customers(id) on delete restrict,
  referrer_customer_id uuid references public.customers(id) on delete restrict,
  referral_date date not null default current_date,
  status text not null default 'pending',
  notes text
);

create table public.documents (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.customers(id) on delete restrict,
  document_type text not null,
  storage_path text not null,
  consent_reference text,
  uploaded_at timestamptz not null default now()
);

create table public.message_templates (
  id uuid primary key default gen_random_uuid(),
  template_name text not null unique,
  channel text not null check (channel in ('dashboard','email','whatsapp','sms')),
  template_body text not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.app_settings (
  setting_key text primary key,
  setting_value jsonb not null,
  updated_at timestamptz not null default now()
);

create table public.audit_logs (
  id bigint generated always as identity primary key,
  actor_id uuid,
  action text not null,
  table_name text not null,
  record_id text,
  old_values jsonb,
  new_values jsonb,
  created_at timestamptz not null default now()
);


-- Human-readable IDs generated inside PostgreSQL (safe under concurrent inserts).
create sequence if not exists public.customer_code_seq;
create sequence if not exists public.transaction_code_seq;
create sequence if not exists public.expense_code_seq;

create or replace function public.assign_business_code()
returns trigger language plpgsql security definer
set search_path = public
as $$
declare v_year text := to_char(now() at time zone 'Asia/Kolkata', 'YYYY');
begin
  if tg_table_name = 'customers' and (new.customer_code is null or new.customer_code = '') then
    new.customer_code := 'HKM-CUS-' || v_year || '-' || lpad(nextval('public.customer_code_seq')::text, 6, '0');
  elsif tg_table_name = 'transactions' and (new.transaction_code is null or new.transaction_code = '') then
    new.transaction_code := 'HKM-TXN-' || v_year || '-' || lpad(nextval('public.transaction_code_seq')::text, 6, '0');
  elsif tg_table_name = 'business_expenses' and (new.expense_code is null or new.expense_code = '') then
    new.expense_code := 'HKM-EXP-' || v_year || '-' || lpad(nextval('public.expense_code_seq')::text, 6, '0');
  end if;
  return new;
end;
$$;

create trigger customers_assign_code before insert on public.customers
for each row execute function public.assign_business_code();
create trigger transactions_assign_code before insert on public.transactions
for each row execute function public.assign_business_code();
create trigger expenses_assign_code before insert on public.business_expenses
for each row execute function public.assign_business_code();

-- Updated-at triggers
do $$
declare t text;
begin
  foreach t in array array['admin_profiles','customers','customer_cards','processing_companies','transactions','renewals','bill_due_schedules','app_settings'] loop
    execute format('create trigger %I before update on public.%I for each row execute function public.set_updated_at()', t || '_set_updated_at', t);
  end loop;
end $$;

-- Percentage commission calculator: stores the applied rate/base on the transaction,
-- so later rule edits do not rewrite historical calculations.
create or replace function public.apply_percentage_commission()
returns trigger language plpgsql security invoker
as $$
declare v_rate numeric(9,4);
begin
  if new.company_id is not null then
    select commission_rate into v_rate
    from public.commission_rules
    where company_id = new.company_id
      and transaction_type = new.transaction_type
      and is_active = true
      and effective_from <= (new.transaction_at at time zone 'Asia/Kolkata')::date
      and (effective_until is null or effective_until >= (new.transaction_at at time zone 'Asia/Kolkata')::date)
    order by effective_from desc
    limit 1;

    if v_rate is not null and new.commission_rate = 0 then
      new.commission_rate := v_rate;
    end if;
  end if;

  if new.commission_base = 0 then
    new.commission_base := new.transaction_amount;
  elsif tg_op = 'UPDATE' and new.commission_base = old.transaction_amount
        and new.transaction_amount <> old.transaction_amount then
    new.commission_base := new.transaction_amount;
  end if;

  if new.commission_rate > 0 then
    new.commission_income := round(new.commission_base * new.commission_rate / 100, 2);
  end if;

  -- Customer charges are revenue. Commission is included only if it is
  -- explicitly recorded as separate commission income; avoid double counting.
  if new.commission_included_in_customer_charge then
    new.gross_revenue := new.customer_charge;
  else
    new.gross_revenue := new.customer_charge + new.commission_income;
  end if;
  new.net_profit := new.gross_revenue - new.processing_fee - new.other_cost - new.tax_expense;
  return new;
end;
$$;

create trigger transactions_calculate_commission
before insert or update of company_id, transaction_type, transaction_amount,
  customer_charge, commission_rate, commission_base, commission_income,
  commission_included_in_customer_charge, processing_fee, other_cost, tax_expense, transaction_at
on public.transactions
for each row execute function public.apply_percentage_commission();

-- Audit trigger. Sensitive data should not be stored in these tables.
create or replace function public.write_audit_log()
returns trigger language plpgsql security definer
set search_path = public
as $$
declare v_id text;
begin
  if tg_op = 'DELETE' then
    v_id := to_jsonb(old)->>'id';
    insert into public.audit_logs(actor_id, action, table_name, record_id, old_values)
    values (auth.uid(), tg_op, tg_table_name, v_id, to_jsonb(old));
    return old;
  elsif tg_op = 'UPDATE' then
    v_id := to_jsonb(new)->>'id';
    insert into public.audit_logs(actor_id, action, table_name, record_id, old_values, new_values)
    values (auth.uid(), tg_op, tg_table_name, v_id, to_jsonb(old), to_jsonb(new));
    return new;
  else
    v_id := to_jsonb(new)->>'id';
    insert into public.audit_logs(actor_id, action, table_name, record_id, new_values)
    values (auth.uid(), tg_op, tg_table_name, v_id, to_jsonb(new));
    return new;
  end if;
end;
$$;

do $$
declare t text;
begin
  foreach t in array array['customers','customer_cards','transactions','renewals','bill_due_schedules','settlements','business_expenses','processing_companies','commission_rules'] loop
    execute format('create trigger %I after insert or update or delete on public.%I for each row execute function public.write_audit_log()', t || '_audit', t);
  end loop;
end $$;

-- Admin-only policies for every application table.
do $$
declare t text;
begin
  foreach t in array array[
    'admin_profiles','banks','customers','customer_contacts','card_networks',
    'customer_cards','processing_companies','commission_rules','transactions',
    'transaction_costs','renewals','bill_due_schedules','reminders','reminder_logs',
    'settlements','ledger_entries','business_expenses','referrals','documents',
    'message_templates','app_settings','audit_logs'
  ] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon', t);
    execute format('grant select, insert, update on public.%I to authenticated', t);
    execute format('create policy %I on public.%I for all to authenticated using (public.is_admin()) with check (public.is_admin())',
      t || '_admin_only', t);
  end loop;
end $$;

-- Audit records and posted ledger entries are read-only to the browser role.
revoke insert, update, delete on public.audit_logs from authenticated;
revoke insert, update, delete on public.ledger_entries from authenticated;

-- Identity sequence privileges for audit_logs.
grant usage, select on sequence public.audit_logs_id_seq to authenticated;

-- Defaults
insert into public.card_networks(network_name) values
 ('Visa'),('Mastercard'),('RuPay'),('American Express'),('Other')
on conflict do nothing;

insert into public.app_settings(setting_key, setting_value) values
 ('currency', '{"code":"INR","symbol":"₹"}'),
 ('timezone', '{"name":"Asia/Kolkata"}'),
 ('renewal_reminder_days', '[8,7,3,1,0]'),
 ('whatsapp_enabled', 'false'),
 ('daily_backup_required', 'true')
on conflict (setting_key) do nothing;

-- Reminder generator. Call from a scheduled Edge Function or pg_cron.
-- Uses local India date; inserts once per event/day using deterministic keys.
create or replace function public.generate_due_reminders(p_days_ahead integer default 8)
returns integer language plpgsql security definer
set search_path = public
as $$
declare v_count integer := 0; v_inserted integer := 0; v_today date := (now() at time zone 'Asia/Kolkata')::date;
begin
  insert into public.reminders
    (customer_id, renewal_id, reminder_type, scheduled_at, channel, idempotency_key)
  select r.customer_id, r.id, 'renewal',
         (v_today::timestamp at time zone 'Asia/Kolkata'),
         'dashboard',
         'renewal:' || r.id::text || ':' || r.next_due_date::text || ':' || d.day_offset::text
  from public.renewals r
  cross join lateral unnest(r.reminder_days) as d(day_offset)
  where r.renewal_status in ('upcoming','due','overdue')
    and r.next_due_date - d.day_offset = v_today
    and d.day_offset between 0 and p_days_ahead
  on conflict (idempotency_key) do nothing;
  get diagnostics v_inserted = row_count;
  v_count := v_inserted;

  insert into public.reminders
    (customer_id, bill_schedule_id, reminder_type, scheduled_at, channel, idempotency_key)
  select b.customer_id, b.id, 'bill_due',
         (v_today::timestamp at time zone 'Asia/Kolkata'),
         'dashboard',
         'bill:' || b.id::text || ':' || b.due_date::text || ':' || d.day_offset::text
  from public.bill_due_schedules b
  cross join lateral unnest(array[8,7,3,1,0]) as d(day_offset)
  where b.payment_status in ('unconfirmed','due','partially_paid','overdue')
    and b.due_date - d.day_offset = v_today
    and d.day_offset between 0 and p_days_ahead
  on conflict (idempotency_key) do nothing;
  get diagnostics v_inserted = row_count;
  v_count := v_count + v_inserted;
  return v_count;
end;
$$;

-- Function execution is not granted to anon/authenticated. Schedule via trusted backend.
revoke all on function public.generate_due_reminders(integer) from public, anon, authenticated;

-- Storage bucket is private. Create policies after bucket creation in Supabase Storage UI/API.
