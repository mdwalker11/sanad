-- Sanad production integrity hardening (restored 2026-12-06)
-- الأصلية طُبقت على Supabase الحي بتاريخ 26/09/2026 ولم تُرفع إلى GitHub،
-- وهذه إعادة بناء من توثيق المحادثة. كل الأوامر idempotent.

-- 1) جعل إعداد العمولة من platform_settings فعّالاً بدل استبداله دائماً بـ 20.00.
create or replace function public.current_commission_rate()
returns numeric
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select numeric_value
       from public.platform_settings
      where key = 'default_commission_rate'),
    20.00
  );
$$;

revoke execute on function public.current_commission_rate() from public;
grant execute on function public.current_commission_rate() to authenticated;

-- 2) bucket الوسائط خاص: لا وصول عام، فقط عبر سياسات storage.objects.
update storage.buckets
set public = false
where id = 'sanad-media';

-- 3) قراءة وسائط الطلب: العميل والعامل المعيّن لنفس الطلب،
--    وليس فقط صاحب مسار الملف.
drop policy if exists "participants read order media" on public.order_media;
create policy "participants read order media"
on public.order_media for select
to authenticated
using (
  exists (
    select 1 from public.service_orders o
    where o.id = order_media.order_id
      and (o.customer_id = auth.uid() or o.selected_worker_id = auth.uid())
  )
);

-- 4) الإشعارات: المستخدم يعدّل حالة القراءة فقط، لا المحتوى.
create or replace function public.guard_notification_update()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.recipient_id is distinct from old.recipient_id
     or new.type is distinct from old.type
     or new.title_ar is distinct from old.title_ar
     or new.body_ar is distinct from old.body_ar
     or new.payload is distinct from old.payload
     or new.created_at is distinct from old.created_at then
    raise exception 'لا يجوز تعديل محتوى الإشعار';
  end if;
  return new;
end;
$$;

drop trigger if exists notifications_content_guard on public.notifications;
create trigger notifications_content_guard
  before update on public.notifications
  for each row execute function public.guard_notification_update();

-- 5) إعدادات المنصة: قراءتها للمستخدمين المسجلين فقط.
alter table public.platform_settings enable row level security;

drop policy if exists "authenticated read platform settings"
  on public.platform_settings;
create policy "authenticated read platform settings"
on public.platform_settings for select
to authenticated
using (true);
