-- 021: تعديل بيانات المستخدمين من لوحة الإدارة — RPC مدقق مع سجل تدقيق.
--
-- إعادة إعمار 2026-12-06 لما بُني حياً 19/10/2026
-- (021_admin_profile_editing.sql الأصلية طُبقت على Supabase).
--
-- المبدأ: لا تعديل مباشر من الواجهة؛ الاسم/الهاتف عبر دوال تتحقق من
-- is_operator() وتسجل القيمة قبل وبعد، وترفض البريد (لا يُعدل من اللوحة).

-- 1) بيانات العميل (profiles: full_name / phone).
create or replace function public.operator_update_customer_profile(
  p_user_id uuid,
  p_name    text default null,
  p_phone   text default null
)
returns public.profiles
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old public.profiles;
  v_new public.profiles;
begin
  if not public.is_operator() then raise exception 'operator_required'; end if;

  select * into v_old from public.profiles where id = p_user_id;
  if v_old.id is null then raise exception 'profile_not_found'; end if;
  if not exists (select 1 from public.user_roles
                 where user_id = p_user_id and role = 'customer') then
    raise exception 'not_a_customer';
  end if;

  update public.profiles
  set full_name = coalesce(nullif(trim(p_name), ''), full_name),
      phone = coalesce(nullif(trim(p_phone), ''), phone)
  where id = p_user_id
  returning * into v_new;

  perform public.admin_audit('update_customer_profile', 'profile', p_user_id::text,
    to_jsonb(v_old), to_jsonb(v_new));
  return v_new;
end;
$$;

revoke execute on function public.operator_update_customer_profile(uuid, text, text) from public;
grant execute on function public.operator_update_customer_profile(uuid, text, text) to authenticated;

-- 2) بيانات العامل: profiles + worker_profiles (الخدمة/المنطقة/الوصف
--    تبقى عبر مسارها الأصلي — هنا الأساسيات فقط كما وُثق).
create or replace function public.operator_update_worker_profile(
  p_worker_id uuid,
  p_name      text default null,
  p_phone     text default null
)
returns public.profiles
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old public.profiles;
  v_new public.profiles;
begin
  if not public.is_operator() then raise exception 'operator_required'; end if;

  select * into v_old from public.profiles where id = p_worker_id;
  if v_old.id is null then raise exception 'profile_not_found'; end if;
  if not exists (select 1 from public.user_roles
                 where user_id = p_worker_id and role = 'worker') then
    raise exception 'not_a_worker';
  end if;

  update public.profiles
  set full_name = coalesce(nullif(trim(p_name), ''), full_name),
      phone = coalesce(nullif(trim(p_phone), ''), phone)
  where id = p_worker_id
  returning * into v_new;

  perform public.admin_audit('update_worker_profile', 'profile', p_worker_id::text,
    to_jsonb(v_old), to_jsonb(v_new));
  return v_new;
end;
$$;

revoke execute on function public.operator_update_worker_profile(uuid, text, text) from public;
grant execute on function public.operator_update_worker_profile(uuid, text, text) to authenticated;

-- 3) قائمة المستخدمين للوحة — الأدوار مدمجة في صف واحد لكل مستخدم.
--    (لا نعتمد على أعمدة طوابع زمنية غير مؤكدة في user_roles.)
create or replace function public.operator_list_users()
returns table (
  user_id     uuid,
  full_name   text,
  phone       text,
  status      text,
  roles       text
)
language sql
stable
security definer
set search_path = public
as $$
  select p.id, p.full_name, p.phone, p.status,
         coalesce(string_agg(distinct r.role, ',' order by r.role), '') as roles
  from public.profiles p
  left join public.user_roles r on r.user_id = p.id
  group by p.id, p.full_name, p.phone, p.status
  order by p.full_name nulls last;
$$;

revoke execute on function public.operator_list_users() from public;
grant execute on function public.operator_list_users() to authenticated;
