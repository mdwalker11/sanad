-- 022: مركز الإعدادات — الخدمات والمناطق وإعدادات التشغيل من اللوحة.
--
-- إعادة إعمار 2026-12-06 لما بُني حياً 19/10/2026 بعد ملاحظة المستخدم:
-- «قسم الإعدادات والصلاحيات كان مختصراً جداً» — القسم القديم كان يعرض
-- نسبة العمولة وقائمة المستخدمين فقط؛ و«الخدمات والمناطق» كانت تعرض
-- الخدمات دون المناطق.
--
-- المتطلب: 019 (admin_audit) و 010 (is_operator).

-- 1) إدارة مناطق الخدمة: إضافة/تعديل/تفعيل — كلها مدققة.
--    (أعمدة الجدول الفعلية: name_ar / name_en / municipality / coverage_status)
create or replace function public.operator_upsert_service_area(
  p_area_id      uuid default null,
  p_name_ar      text,
  p_municipality text default 'طرابلس',
  p_active       boolean default true
)
returns public.service_areas
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old public.service_areas;
  v_new public.service_areas;
begin
  if not public.is_operator() then raise exception 'operator_required'; end if;
  if nullif(trim(p_name_ar), '') is null then raise exception 'invalid_area_name'; end if;

  if p_area_id is not null then
    select * into v_old from public.service_areas where id = p_area_id;
    if v_old.id is null then raise exception 'area_not_found'; end if;
    update public.service_areas
    set name_ar = trim(p_name_ar),
        municipality = coalesce(nullif(trim(p_municipality), ''), municipality),
        coverage_status = case when p_active then 'active' else 'inactive' end
    where id = p_area_id
    returning * into v_new;
  else
    insert into public.service_areas (name_ar, name_en, municipality, coverage_status)
    values (trim(p_name_ar), null,
            coalesce(nullif(trim(p_municipality), ''), 'طرابلس'),
            case when p_active then 'active' else 'inactive' end)
    returning * into v_new;
  end if;

  perform public.admin_audit('upsert_service_area', 'service_area', v_new.id::text,
    case when v_old.id is null then null else to_jsonb(v_old) end, to_jsonb(v_new));
  return v_new;
end;
$$;

revoke execute on function public.operator_upsert_service_area(uuid, text, text, boolean) from public;
grant execute on function public.operator_upsert_service_area(uuid, text, text, boolean) to authenticated;

-- 2) قراءة إعدادات التشغيل الحالية (كلها من platform_settings).
create or replace function public.operator_get_settings()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'default_commission_rate',
      coalesce((select numeric_value from public.platform_settings
                where key = 'default_commission_rate'), 20.00),
    'settlement_due_days',
      coalesce((select numeric_value from public.platform_settings
                where key = 'settlement_due_days'), 7),
    'max_media_size_mb',
      coalesce((select numeric_value from public.platform_settings
                where key = 'max_media_size_mb'), 10)
  );
$$;

revoke execute on function public.operator_get_settings() from public;
grant execute on function public.operator_get_settings() to authenticated;

-- 3) تحديث إعداد رقمي عام — مقيد بقائمة مفاتيح مسموحة فقط.
create or replace function public.operator_set_setting(
  p_key   text,
  p_value numeric
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare v_old numeric;
begin
  if not public.is_operator() then raise exception 'operator_required'; end if;
  if p_key not in ('default_commission_rate', 'settlement_due_days', 'max_media_size_mb') then
    raise exception 'unknown_setting_key';
  end if;
  if p_value is null or p_value < 0 then raise exception 'invalid_setting_value'; end if;
  if p_key = 'default_commission_rate' and p_value > 100 then
    raise exception 'commission_rate_out_of_range';
  end if;

  select numeric_value into v_old from public.platform_settings where key = p_key;

  insert into public.platform_settings (key, numeric_value, updated_at)
  values (p_key, p_value, now())
  on conflict (key) do update set numeric_value = excluded.numeric_value, updated_at = now();

  perform public.admin_audit('set_setting', 'platform_settings', p_key,
    jsonb_build_object('value', v_old), jsonb_build_object('value', p_value));
end;
$$;

revoke execute on function public.operator_set_setting(text, numeric) from public;
grant execute on function public.operator_set_setting(text, numeric) to authenticated;

-- 4) قوائم اللوحة: الخدمات والمناطق في استدعاء واحد.
create or replace function public.operator_list_services()
returns setof public.services
language sql
stable
security definer
set search_path = public
as $$ select * from public.services order by name_ar; $$;

create or replace function public.operator_list_service_areas()
returns setof public.service_areas
language sql
stable
security definer
set search_path = public
as $$ select * from public.service_areas order by name_ar; $$;

revoke execute on function public.operator_list_services() from public;
grant execute on function public.operator_list_services() to authenticated;
revoke execute on function public.operator_list_service_areas() from public;
grant execute on function public.operator_list_service_areas() to authenticated;
