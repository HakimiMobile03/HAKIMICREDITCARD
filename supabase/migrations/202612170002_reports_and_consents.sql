
-- Hakimi Credit Card: consent records and advanced reporting.
-- Customer-facing consent snapshots intentionally exclude internal commission,
-- company earnings, customer payout, settlement amounts and internal profit.

create table public.customer_consents (
  id uuid primary key default gen_random_uuid(),
  consent_code text unique,
  customer_id uuid not null references public.customers(id) on delete restrict,
  customer_name_snapshot text not null,
  mobile_snapshot text not null,
  bank_name_snapshot text,
  card_last_four text check (card_last_four is null or card_last_four ~ '^[0-9]{4}$'),
  transaction_type text not null,
  transaction_amount numeric(14,2) check (transaction_amount >= 0 or transaction_amount is null),
  customer_charge_percent numeric(9,4) check (customer_charge_percent >= 0 or customer_charge_percent <= 100 or customer_charge_percent is null),
  customer_charge_amount numeric(14,2) not null default 0 check (customer_charge_amount >= 0),
  renewal_charges numeric(14,2) check (renewal_charges >= 0 or renewal_charges is null),
  document_type text check (document_type in ('aadhaar','pan') or document_type is null),
  document_number_last4 text check (document_number_last4 is null or document_number_last4 ~ '^[A-Za-z0-9]{4}$'),
  consent_text_version text not null default 'v1',
  consent_given boolean not null default false,
  identity_data_consent boolean not null default false,
  identity_data_consent_at timestamptz,
  consented_by_name text,
  consented_at timestamptz,
  created_at timestamptz not null default now(),
  voided_at timestamptz,
  void_reason text,
  check (
    (transaction_type = 'renewal' and renewal_charges is not null)
    or transaction_type <> 'renewal'
  ),
  check (
    (consent_given = false and consented_at is null)
    or (consent_given = true and consented_at is not null)
  )
);


-- Encrypted identity values are isolated from ordinary consent reads.
-- Only trusted Edge Functions using the service role can access this table.
create table public.customer_identity_secrets (
  consent_id uuid primary key references public.customer_consents(id) on delete restrict,
  document_number_ciphertext text not null,
  created_at timestamptz not null default now()
);
alter table public.customer_identity_secrets enable row level security;
revoke all on public.customer_identity_secrets from public, anon, authenticated;

create sequence if not exists public.consent_code_seq;
create or replace function public.assign_consent_code()
returns trigger language plpgsql
as $$
begin
  if new.consent_code is null or new.consent_code = '' then
    new.consent_code := 'HKM-CON-' ||
      to_char(now() at time zone 'Asia/Kolkata','YYYY') || '-' ||
      lpad(nextval('public.consent_code_seq')::text,6,'0');
  end if;
  return new;
end;
$$;
create trigger customer_consents_assign_code
before insert on public.customer_consents
for each row execute function public.assign_consent_code();

-- Report RPC: filters by India-local date, optional bank/card/company/type/method/status.
create or replace function public.get_business_report(
  p_from date,
  p_to date,
  p_bank_id uuid default null,
  p_card_id uuid default null,
  p_company_id uuid default null,
  p_transaction_type text default null,
  p_processing_method text default null,
  p_transaction_status text default null
)
returns table (
  total_transactions bigint,
  successful_transactions bigint,
  failed_transactions bigint,
  transaction_volume numeric,
  customer_charges numeric,
  commission_income numeric,
  processing_fees numeric,
  other_costs numeric,
  tax_expense numeric,
  net_profit numeric,
  pending_settlement_count bigint,
  pending_settlement_amount numeric
)
language plpgsql
stable
security invoker
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'admin access required' using errcode = '42501';
  end if;
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'invalid report date range';
  end if;

  return query
  select
    count(*)::bigint,
    count(*) filter (where t.transaction_status = 'successful')::bigint,
    count(*) filter (where t.transaction_status = 'failed')::bigint,
    coalesce(sum(t.transaction_amount) filter (where t.transaction_status = 'successful'),0)::numeric,
    coalesce(sum(t.customer_charge) filter (where t.transaction_status = 'successful'),0)::numeric,
    coalesce(sum(t.commission_income) filter (where t.transaction_status = 'successful'),0)::numeric,
    coalesce(sum(t.processing_fee) filter (where t.transaction_status = 'successful'),0)::numeric,
    coalesce(sum(t.other_cost) filter (where t.transaction_status = 'successful'),0)::numeric,
    coalesce(sum(t.tax_expense) filter (where t.transaction_status = 'successful'),0)::numeric,
    coalesce(sum(t.net_profit) filter (where t.transaction_status = 'successful'),0)::numeric,
    count(*) filter (where t.settlement_status in ('pending','partially_settled'))::bigint,
    coalesce(sum(t.transaction_amount) filter (where t.settlement_status in ('pending','partially_settled')),0)::numeric
  from public.transactions t
  left join public.customer_cards cc on cc.id = t.card_id
  where t.transaction_at >= (p_from::timestamp at time zone 'Asia/Kolkata')
    and t.transaction_at < ((p_to + 1)::timestamp at time zone 'Asia/Kolkata')
    and (p_bank_id is null or cc.bank_id = p_bank_id)
    and (p_card_id is null or t.card_id = p_card_id)
    and (p_company_id is null or t.company_id = p_company_id)
    and (p_transaction_type is null or t.transaction_type = p_transaction_type)
    and (p_processing_method is null or t.processing_method = p_processing_method)
    and (p_transaction_status is null or t.transaction_status = p_transaction_status);
end;
$$;

revoke all on function public.get_business_report(date,date,uuid,uuid,uuid,text,text,text) from public, anon;
grant execute on function public.get_business_report(date,date,uuid,uuid,uuid,text,text,text) to authenticated;

alter table public.customer_consents enable row level security;
revoke all on public.customer_consents from anon;
grant select, insert, update on public.customer_consents to authenticated;
create policy customer_consents_admin_only
on public.customer_consents for all to authenticated
using (public.is_admin()) with check (public.is_admin());

-- Full Aadhaar/PAN values are encrypted by the save-customer-consent Edge Function
-- and stored separately in customer_identity_secrets. The browser only receives last four.


-- Date-bucket breakdown for daily, weekly or monthly trend reports.
create or replace function public.get_business_report_trend(
  p_from date, p_to date, p_group_by text default 'day',
  p_bank_id uuid default null, p_card_id uuid default null,
  p_company_id uuid default null, p_transaction_type text default null,
  p_processing_method text default null, p_transaction_status text default null
)
returns table (
  period_start date, total_transactions bigint, transaction_volume numeric,
  customer_charges numeric, commission_income numeric, net_profit numeric
)
language plpgsql stable security invoker set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'admin access required' using errcode = '42501';
  end if;
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'invalid report date range';
  end if;
  if p_group_by not in ('day','week','month') then
    raise exception 'group must be day, week or month';
  end if;
  return query
  select date_trunc(p_group_by, t.transaction_at at time zone 'Asia/Kolkata')::date,
    count(*)::bigint,
    coalesce(sum(t.transaction_amount) filter (where t.transaction_status = 'successful'),0)::numeric,
    coalesce(sum(t.customer_charge) filter (where t.transaction_status = 'successful'),0)::numeric,
    coalesce(sum(t.commission_income) filter (where t.transaction_status = 'successful'),0)::numeric,
    coalesce(sum(t.net_profit) filter (where t.transaction_status = 'successful'),0)::numeric
  from public.transactions t
  left join public.customer_cards cc on cc.id = t.card_id
  where t.transaction_at >= (p_from::timestamp at time zone 'Asia/Kolkata')
    and t.transaction_at < ((p_to + 1)::timestamp at time zone 'Asia/Kolkata')
    and (p_bank_id is null or cc.bank_id = p_bank_id)
    and (p_card_id is null or t.card_id = p_card_id)
    and (p_company_id is null or t.company_id = p_company_id)
    and (p_transaction_type is null or t.transaction_type = p_transaction_type)
    and (p_processing_method is null or t.processing_method = p_processing_method)
    and (p_transaction_status is null or t.transaction_status = p_transaction_status)
  group by 1 order by 1;
end;
$$;
revoke all on function public.get_business_report_trend(date,date,text,uuid,uuid,uuid,text,text,text) from public, anon;
grant execute on function public.get_business_report_trend(date,date,text,uuid,uuid,uuid,text,text,text) to authenticated;


-- Card-wise comparison for a selected date range.
create or replace function public.get_card_performance_report(
  p_from date, p_to date, p_bank_id uuid default null, p_company_id uuid default null
)
returns table (
  card_id uuid, bank_name text, card_holder_name text, last_four text,
  total_transactions bigint, transaction_volume numeric,
  customer_charges numeric, commission_income numeric, net_profit numeric
)
language plpgsql stable security invoker set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'admin access required' using errcode = '42501';
  end if;
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'invalid report date range';
  end if;
  return query
  select cc.id, b.bank_name, cc.card_holder_name, cc.last_four,
    count(t.id)::bigint,
    coalesce(sum(t.transaction_amount),0)::numeric,
    coalesce(sum(t.customer_charge),0)::numeric,
    coalesce(sum(t.commission_income),0)::numeric,
    coalesce(sum(t.net_profit),0)::numeric
  from public.customer_cards cc
  left join public.banks b on b.id=cc.bank_id
  join public.transactions t on t.card_id=cc.id
  where t.transaction_status='successful'
    and t.transaction_at >= (p_from::timestamp at time zone 'Asia/Kolkata')
    and t.transaction_at < ((p_to + 1)::timestamp at time zone 'Asia/Kolkata')
    and (p_bank_id is null or cc.bank_id=p_bank_id)
    and (p_company_id is null or t.company_id=p_company_id)
  group by cc.id,b.bank_name,cc.card_holder_name,cc.last_four
  order by coalesce(sum(t.transaction_amount),0) desc;
end;
$$;
revoke all on function public.get_card_performance_report(date,date,uuid,uuid) from public, anon;
grant execute on function public.get_card_performance_report(date,date,uuid,uuid) to authenticated;
