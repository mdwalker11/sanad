-- 019: طبقة الإدارة الحقيقية — سجل تدقيق + مؤشرات + إجراءات إدارية مدققة.
--
-- إعادة إعمار 2026-12-06 لما بُني حياً 19/10/2026 (Migration 019 الأصلية
-- طُبقت عبر Management API وأعيد HTTP 201، ثم ضاعت مع بيئة العمل).
-- المبدأ الموثق: كل تغيير إداري يمر عبر RPC يتحقق من is_operator()
-- ويكتب في سجل التدقيق — لا تعديل مباشر عبر الواجهات.
--
-- المتطلب: 010_operator_console.sql (is_operator) مطبقة.

-- 1) سجل التدقيق: من فعل، ماذا، الكيان المتأثر، القيمة قبل وبعد، متى.
create table if not exists public.admin_audit_log (
  id          bigint generated always as identity primary key,
  actor_id    uuid not null,
  action      text not null,
  entity      text not null,
  entity_id   text,
  old_value   jsonb,
  new_value   jsonb,
  created_at  timestamptz not null default now()
);

create index if not exists admin_audit_log_created_at_idx
  on public.admin_audit_log (created_at desc);
create index if not exists admin_audit_log_entity_idx
  on public.admin_audit_log (entity);

alter table public.admin_audit_log enable row level security;

drop policy if exists "operators read audit log" on public.admin_audit_log;
create policy "operators read audit log"
on public.admin_audit_log for select
to authenticated using (public.is_operator());

-- لا سياسات كتابة: القيد يُدرج فقط من دوال security definer مدققة.

-- 2) مُسجّل التدقيق الموحد.
create or replace function public.admin_audit(
  p_action    text,
  p_entity    text,
  p_entity_id text,
  p_old_value jsonb default null,
  p_new_value jsonb default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_operator() then raise exception 'operator_required'; end if;
  insert into public.admin_audit_log (actor_id, action, entity, entity_id, old_value, new_value)
  values (auth.uid(), p_action, p_entity, p_entity_id, p_old_value, p_new_value);
end;
$$;

revoke execute on function public.admin_audit(text, text, text, jsonb, jsonb) from public;
grant execute on function public.admin_audit(text, text, text, jsonb, jsonb) to authenticated;

-- 3) مؤشرات اللوحة الرئيسية — قراءة واحدة بدل استعلامات متفرقة.
create or replace function public.admin_dashboard_stats()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'customers', (select count(*) from public.user_roles where role = 'customer' and is_active),
    'workers', (select count(*) from public.user_roles where role = 'worker' and is_active),
    'workers_pending_review',
      (select count(*) from public.worker_profiles where verification_status = 'pending'),
    'orders_open',
      (select count(*) from public.service_orders
        where status not in ('completed', 'cancelled')),
    'complaints_open',
      (select count(*) from public.complaints
        where status not in ('resolved', 'rejected')),
    'commission_revenue',
      (select coalesce(sum(commission_amount), 0) from public.settlements
        where status = 'paid'),
    'settlements_due',
      (select count(*) from public.settlements where status = 'due'),
    'settlements_paid',
      (select count(*) from public.settlements where status = 'paid'),
    'last_admin_activity',
      (select max(created_at) from public.admin_audit_log)
  );
$$;

revoke execute on function public.admin_dashboard_stats() from public;
grant execute on function public.admin_dashboard_stats() to authenticated;

-- 4) حالة الحساب: تفعيل/تعليق/حظر — عبر الأدوار مع تدقيق وإشعار.
create or replace function public.operator_set_account_status(
  p_user_id uuid,
  p_status  text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old jsonb;
begin
  if not public.is_operator() then raise exception 'operator_required'; end if;
  if p_status not in ('active', 'suspended', 'banned') then
    raise exception 'invalid_account_status';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object('role', role, 'is_active', is_active)), '[]'::jsonb)
    into v_old
  from public.user_roles where user_id = p_user_id;

  update public.user_roles
  set is_active = (p_status = 'active')
  where user_id = p_user_id;

  update public.profiles
  set status = case p_status
                  when 'active' then 'active'
                  when 'suspended' then 'suspended'
                  else 'banned' end
  where id = p_user_id;

  insert into public.notifications(recipient_id, type, title_ar, body_ar, payload)
  values (p_user_id, 'account_status', 'تحديث حالة الحساب',
    'حالة حسابك الآن: ' || p_status,
    jsonb_build_object('status', p_status))
  on conflict do nothing;

  perform public.admin_audit('set_account_status', 'user', p_user_id::text, v_old,
    jsonb_build_object('status', p_status));
end;
$$;

revoke execute on function public.operator_set_account_status(uuid, text) from public;
grant execute on function public.operator_set_account_status(uuid, text) to authenticated;

-- 5) تسجيل التسوية النقدية: مقبوضة + رقم مرجعي + تدقيق.
alter table public.settlements add column if not exists paid_at timestamptz;
alter table public.settlements add column if not exists payment_reference text;

create or replace function public.operator_mark_settlement_paid(
  p_settlement_id uuid,
  p_reference     text default null
)
returns public.settlements
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old public.settlements;
  v_new public.settlements;
begin
  if not public.is_operator() then raise exception 'operator_required'; end if;

  select * into v_old from public.settlements where id = p_settlement_id;
  if v_old.id is null then raise exception 'settlement_not_found'; end if;

  update public.settlements
  set status = 'paid',
      amount_collected = coalesce(amount_collected, gross_amount),
      paid_at = now(),
      payment_reference = nullif(trim(p_reference), '')
  where id = p_settlement_id
  returning * into v_new;

  perform public.admin_audit('mark_settlement_paid', 'settlement', p_settlement_id::text,
    to_jsonb(v_old), to_jsonb(v_new));
  return v_new;
end;
$$;

revoke execute on function public.operator_mark_settlement_paid(uuid, text) from public;
grant execute on function public.operator_mark_settlement_paid(uuid, text) to authenticated;

-- 6) تفعيل/تعطيل الخدمة.
create or replace function public.operator_set_service_active(
  p_service_id uuid,
  p_active     boolean
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare v_old jsonb; v_new jsonb;
begin
  if not public.is_operator() then raise exception 'operator_required'; end if;
  select to_jsonb(s) into v_old from public.services s where id = p_service_id;
  if v_old is null then raise exception 'service_not_found'; end if;

  update public.services set is_active = p_active, updated_at = now()
  where id = p_service_id
  returning to_jsonb(services) into v_new;

  perform public.admin_audit('set_service_active', 'service', p_service_id::text, v_old, v_new);
end;
$$;

revoke execute on function public.operator_set_service_active(uuid, boolean) from public;
grant execute on function public.operator_set_service_active(uuid, boolean) to authenticated;

-- 7) نسبة العمولة من اللوحة — مقيدة بين 0 و100.
create or replace function public.operator_set_commission_rate(
  p_rate numeric
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare v_old numeric;
begin
  if not public.is_operator() then raise exception 'operator_required'; end if;
  if p_rate is null or p_rate < 0 or p_rate > 100 then
    raise exception 'commission_rate_out_of_range';
  end if;

  select numeric_value into v_old
  from public.platform_settings where key = 'default_commission_rate';

  insert into public.platform_settings (key, numeric_value, updated_at)
  values ('default_commission_rate', round(p_rate, 2), now())
  on conflict (key) do update
  set numeric_value = round(p_rate, 2), updated_at = now();

  perform public.admin_audit('set_commission_rate', 'platform_settings',
    'default_commission_rate',
    jsonb_build_object('rate', v_old), jsonb_build_object('rate', round(p_rate, 2)));
end;
$$;

revoke execute on function public.operator_set_commission_rate(numeric) from public;
grant execute on function public.operator_set_commission_rate(numeric) to authenticated;
