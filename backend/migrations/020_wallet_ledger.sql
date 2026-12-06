-- 020: المحفظة الداخلية — دفتر قيود Append-only لكل عامل.
--
-- إعادة إعمار 2026-12-06 لما بُني حياً 19/10/2026 واختُبر بدورة مالية
-- كاملة 20/10 (تسوية 250 → عمولة 50 → صافي 200 → سحب 200 → حجز → صرف).
--
-- النموذج الموثق:
--   * Wallet account لكل عامل (worker_wallets).
--   * Ledger append-only لا يمكن للعامل أو المشرف تعديل قيوده السابقة.
--   * قيد earning عند تسجيل تحصيل التسوية (وليس عند استحقاقها — الرصيد
--     المتاح يبقى 0 طالما التسوية due).
--   * أنواع القيود: earning / withdrawal_hold / withdrawal_reversal /
--     withdrawal_paid.
--   * طلبات سحب بحالات pending/approved/paid/rejected.
--   * منع تكرار قيد نفس التسوية أو نفس السحب (قيود فريدة).
--   * الأرصدة ثلاثية: متاح / محجوز / أرباح كلية + مدفوعات كلية.
--
-- معادلة الرصيد (الإصلاح الموثق قبل التطبيق الأصلي): يجب جمع كل القيود
-- الدائنة والمدينة مع فصل المبلغ المحجوز، وإلا يُخصم الحجز مرتين:
--   held     = sum(withdrawal_hold) - sum(withdrawal_reversal)
--   available = lifetime_earned - lifetime_paid - held
--
-- المتطلب: 019_admin_console_audit.sql (admin_audit) و
-- 010_operator_console.sql (is_operator).

-- 1) جداول المحفظة.
create table if not exists public.worker_wallets (
  worker_id  uuid primary key,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.wallet_ledger (
  id             bigint generated always as identity primary key,
  worker_id      uuid not null,
  entry_type     text not null
    check (entry_type in
      ('earning', 'withdrawal_hold', 'withdrawal_reversal', 'withdrawal_paid')),
  amount         numeric(12,2) not null check (amount > 0),
  settlement_id  uuid,
  withdrawal_id  uuid,
  note           text,
  created_by     uuid,
  created_at     timestamptz not null default now()
);

create index if not exists wallet_ledger_worker_idx on public.wallet_ledger (worker_id, created_at desc);

-- منع تكرار قيد نفس التسوية (قيد earning واحد لكل تسوية).
create unique index if not exists wallet_ledger_earning_unique
  on public.wallet_ledger (settlement_id)
  where entry_type = 'earning' and settlement_id is not null;

-- منع تكرار قيد السحب لكل نوع (حجز/انعكاس/صرف واحد لكل سحب).
create unique index if not exists wallet_ledger_withdrawal_type_unique
  on public.wallet_ledger (withdrawal_id, entry_type)
  where withdrawal_id is not null;

create table if not exists public.wallet_withdrawals (
  id               uuid primary key default gen_random_uuid(),
  worker_id        uuid not null,
  amount           numeric(12,2) not null check (amount > 0),
  destination_hint text,
  status           text not null default 'pending'
    check (status in ('pending', 'approved', 'paid', 'rejected')),
  requested_at     timestamptz not null default now(),
  decided_by       uuid,
  decided_at       timestamptz,
  paid_reference   text
);

create index if not exists wallet_withdrawals_worker_idx
  on public.wallet_withdrawals (worker_id, requested_at desc);
create index if not exists wallet_withdrawals_status_idx
  on public.wallet_withdrawals (status);

-- 2) RLS: العامل يرى محفظته فقط، والمشرف يرى الكل؛ الكتابة عبر RPC فقط.
alter table public.worker_wallets enable row level security;
alter table public.wallet_ledger enable row level security;
alter table public.wallet_withdrawals enable row level security;

drop policy if exists "workers read own wallet" on public.worker_wallets;
create policy "workers read own wallet"
on public.worker_wallets for select
to authenticated using (worker_id = auth.uid());

drop policy if exists "operators read all wallets" on public.worker_wallets;
create policy "operators read all wallets"
on public.worker_wallets for select
to authenticated using (public.is_operator());

drop policy if exists "workers read own ledger" on public.wallet_ledger;
create policy "workers read own ledger"
on public.wallet_ledger for select
to authenticated using (worker_id = auth.uid());

drop policy if exists "operators read all ledger" on public.wallet_ledger;
create policy "operators read all ledger"
on public.wallet_ledger for select
to authenticated using (public.is_operator());

drop policy if exists "workers read own withdrawals" on public.wallet_withdrawals;
create policy "workers read own withdrawals"
on public.wallet_withdrawals for select
to authenticated using (worker_id = auth.uid());

drop policy if exists "operators read all withdrawals" on public.wallet_withdrawals;
create policy "operators read all withdrawals"
on public.wallet_withdrawals for select
to authenticated using (public.is_operator());

-- لا سياسات insert/update/delete للعملاء أو المشرفين على القيود —
-- القيود تُدرج فقط من الدوال المدققة أدناه (Append-only).

-- 3) إنشاء المحفظة تلقائياً مع ملف العامل (وعند أول استخدام).
create or replace function public.ensure_worker_wallet(p_worker_id uuid)
returns public.worker_wallets
language sql
security definer
set search_path = public
as $$
  insert into public.worker_wallets (worker_id)
  values (p_worker_id)
  on conflict (worker_id) do update set updated_at = now()
  returning *;
$$;

revoke execute on function public.ensure_worker_wallet(uuid) from public;
grant execute on function public.ensure_worker_wallet(uuid) to authenticated;

create or replace function public.ensure_worker_wallet_for_profile()
returns trigger
language sql
security definer
set search_path = public
as $$
  select public.ensure_worker_wallet(new.user_id);
$$;

drop trigger if exists ensure_wallet_for_worker_profile on public.worker_profiles;
create trigger ensure_wallet_for_worker_profile
  after insert on public.worker_profiles
  for each row execute function public.ensure_worker_wallet_for_profile();

-- 4) قيد earning عند تسجيل تحصيل التسوية (status → paid).
create or replace function public.wallet_credit_settlement_on_paid()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status = 'paid' and old.status is distinct from new.status then
    perform public.ensure_worker_wallet(new.worker_id);
    insert into public.wallet_ledger
      (worker_id, entry_type, amount, settlement_id, note, created_by)
    values (new.worker_id, 'earning', new.worker_net_amount, new.id,
            'أرباح تسوية مغلق/مُحصّلة', auth.uid())
    on conflict do nothing; -- قيد الفهرس الفريد يمنع التكرار أصلاً.
  end if;
  return new;
end;
$$;

drop trigger if exists wallet_credit_after_settlement_paid on public.settlements;
create trigger wallet_credit_after_settlement_paid
  after update on public.settlements
  for each row execute function public.wallet_credit_settlement_on_paid();

-- 5) أرصدة المحفظة — متاح/محجوز/أرباح كلية/مدفوعات كلية.
create or replace function public.get_worker_wallet()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  with bal as (
    select
      coalesce(sum(amount) filter (where entry_type = 'earning'), 0)              as earned,
      coalesce(sum(amount) filter (where entry_type = 'withdrawal_paid'), 0)      as paid,
      coalesce(sum(amount) filter (where entry_type = 'withdrawal_hold'), 0)
        - coalesce(sum(amount) filter (where entry_type = 'withdrawal_reversal'), 0)
                                                                                  as held
    from public.wallet_ledger
    where worker_id = auth.uid()
  )
  select jsonb_build_object(
    'worker_id', auth.uid(),
    'available', earned - paid - held,
    'held', held,
    'lifetime_earned', earned,
    'lifetime_paid', paid,
    'pending_withdrawals',
      (select count(*) from public.wallet_withdrawals
        where worker_id = auth.uid() and status in ('pending', 'approved'))
  )
  from bal;
$$;

revoke execute on function public.get_worker_wallet() from public;
grant execute on function public.get_worker_wallet() to authenticated;

-- 6) طلب سحب من العامل: يتحقق من الرصيد المتاح ثم يحجز المبلغ.
create or replace function public.request_worker_withdrawal(
  p_amount           numeric,
  p_destination_hint text default null
)
returns public.wallet_withdrawals
language plpgsql
security definer
set search_path = public
as $$
declare
  v_wallet jsonb;
  v_available numeric;
  v_withdrawal public.wallet_withdrawals;
begin
  v_wallet := public.get_worker_wallet();
  v_available := coalesce((v_wallet ->> 'available')::numeric, 0);

  if p_amount is null or p_amount <= 0 then raise exception 'invalid_amount'; end if;
  if p_amount > v_available then raise exception 'insufficient_balance'; end if;

  insert into public.wallet_withdrawals (worker_id, amount, destination_hint)
  values (auth.uid(), round(p_amount, 2), nullif(trim(p_destination_hint), ''))
  returning * into v_withdrawal;

  perform public.ensure_worker_wallet(auth.uid());

  insert into public.wallet_ledger
    (worker_id, entry_type, amount, withdrawal_id, note, created_by)
  values (auth.uid(), 'withdrawal_hold', round(p_amount, 2), v_withdrawal.id,
          'حجز مبلغ سحب', auth.uid());

  return v_withdrawal;
end;
$$;

revoke execute on function public.request_worker_withdrawal(numeric, text) from public;
grant execute on function public.request_worker_withdrawal(numeric, text) to authenticated;

-- 7) صرف السحب من المشرف: انعكاس الحجز + قيد الصرف + تدقيق + إشعار.
--    (النوعان منفصلان — هذا إصلاح الخلل الموثق: كان الانعكاس يستخدم نوع
--    القيد نفسه فيمنع الفهرس الفريد التكرار عند صرف أكثر من سحب.)
create or replace function public.operator_pay_withdrawal(
  p_withdrawal_id uuid,
  p_reference     text default null
)
returns public.wallet_withdrawals
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old public.wallet_withdrawals;
  v_new public.wallet_withdrawals;
begin
  if not public.is_operator() then raise exception 'operator_required'; end if;

  select * into v_old from public.wallet_withdrawals where id = p_withdrawal_id;
  if v_old.id is null then raise exception 'withdrawal_not_found'; end if;
  if v_old.status not in ('pending', 'approved') then
    raise exception 'withdrawal_not_payable';
  end if;

  insert into public.wallet_ledger (worker_id, entry_type, amount, withdrawal_id, note, created_by)
  values (v_old.worker_id, 'withdrawal_reversal', v_old.amount, v_old.id,
          'تحرير الحجز عند الصرف', auth.uid())
  on conflict do nothing;

  insert into public.wallet_ledger (worker_id, entry_type, amount, withdrawal_id, note, created_by)
  values (v_old.worker_id, 'withdrawal_paid', v_old.amount, v_old.id,
          'صرف سحب', auth.uid())
  on conflict do nothing;

  update public.wallet_withdrawals
  set status = 'paid', decided_by = auth.uid(), decided_at = now(),
      paid_reference = nullif(trim(p_reference), '')
  where id = p_withdrawal_id
  returning * into v_new;

  insert into public.notifications(recipient_id, type, title_ar, body_ar, payload)
  values (v_old.worker_id, 'withdrawal', 'تم صرف سحبك',
    'تم صرف مبلغ ' || v_old.amount::text || ' د.ل', 
    jsonb_build_object('withdrawal_id', v_old.id, 'status', 'paid'))
  on conflict do nothing;

  perform public.admin_audit('pay_withdrawal', 'wallet_withdrawal', p_withdrawal_id::text,
    to_jsonb(v_old), to_jsonb(v_new));
  return v_new;
end;
$$;

revoke execute on function public.operator_pay_withdrawal(uuid, text) from public;
grant execute on function public.operator_pay_withdrawal(uuid, text) to authenticated;

-- 8) رفض السحب: تحرير الحجز + تدقيق + إشعار.
create or replace function public.operator_reject_withdrawal(
  p_withdrawal_id uuid,
  p_reason        text default null
)
returns public.wallet_withdrawals
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old public.wallet_withdrawals;
  v_new public.wallet_withdrawals;
begin
  if not public.is_operator() then raise exception 'operator_required'; end if;

  select * into v_old from public.wallet_withdrawals where id = p_withdrawal_id;
  if v_old.id is null then raise exception 'withdrawal_not_found'; end if;
  if v_old.status not in ('pending', 'approved') then
    raise exception 'withdrawal_not_rejectable';
  end if;

  insert into public.wallet_ledger (worker_id, entry_type, amount, withdrawal_id, note, created_by)
  values (v_old.worker_id, 'withdrawal_reversal', v_old.amount, v_old.id,
          'تحرير الحجز عند رفض السحب', auth.uid())
  on conflict do nothing;

  update public.wallet_withdrawals
  set status = 'rejected', decided_by = auth.uid(), decided_at = now()
  where id = p_withdrawal_id
  returning * into v_new;

  insert into public.notifications(recipient_id, type, title_ar, body_ar, payload)
  values (v_old.worker_id, 'withdrawal', 'تحديث طلب السحب',
    'تم رفض طلب السحب' || case when nullif(trim(p_reason), '') is not null
                              then ': ' || trim(p_reason) else '' end,
    jsonb_build_object('withdrawal_id', v_old.id, 'status', 'rejected'))
  on conflict do nothing;

  perform public.admin_audit('reject_withdrawal', 'wallet_withdrawal', p_withdrawal_id::text,
    to_jsonb(v_old), to_jsonb(v_new));
  return v_new;
end;
$$;

revoke execute on function public.operator_reject_withdrawal(uuid, text) from public;
grant execute on function public.operator_reject_withdrawal(uuid, text) to authenticated;

-- 9) قراءة إدارية: كل المحافظ وطلبات السحب (للوحة).
create or replace function public.operator_list_withdrawals(
  p_status text default null
)
returns setof public.wallet_withdrawals
language sql
stable
security definer
set search_path = public
as $$
  select * from public.wallet_withdrawals
  where p_status is null or status = p_status
  order by requested_at desc;
$$;

revoke execute on function public.operator_list_withdrawals(text) from public;
grant execute on function public.operator_list_withdrawals(text) to authenticated;
