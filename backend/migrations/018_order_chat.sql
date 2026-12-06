-- Sanad order chat (restored 2026-12-06)
-- الأصلية كُتبت 08/10/2026 ولم تُرفع إلى GitHub ولم تُطبق على Supabase الحي
-- (timeout يومها) — وهذه إعادة بناء من توثيق المحادثة. كل الأوامر idempotent.
-- ملاحظة: Realtime وPush غير مفعلين — مرحلة مستقلة لاحقة.

-- 1) جدول رسائل الطلب: نص أو وسائط، مع قيد يمنع الرسالة الفارغة.

create table if not exists public.order_messages (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.service_orders(id) on delete cascade,
  sender_id uuid not null references public.profiles(id),
  text text,
  media_path text,
  created_at timestamptz not null default now(),
  read_at timestamptz,
  constraint order_message_not_empty
    check (coalesce(trim(text), '') <> '' or media_path is not null)
);

create index if not exists order_messages_order_idx
  on public.order_messages(order_id, created_at);
create index if not exists order_messages_sender_idx
  on public.order_messages(sender_id);

alter table public.order_messages enable row level security;

-- 2) القراءة: العميل أو العامل المعيّن لنفس الطلب فقط.

drop policy if exists "order participants read messages" on public.order_messages;
create policy "order participants read messages"
on public.order_messages for select
to authenticated
using (
  exists (
    select 1 from public.service_orders o
    where o.id = order_messages.order_id
      and (o.customer_id = auth.uid() or o.selected_worker_id = auth.uid())
  )
);

-- 3) الإرسال: المرسل هو المستخدم الحالي وهو طرف في الطلب.
--    لا يرسل خارجي ولا باسم شخص آخر.

drop policy if exists "order participants send messages" on public.order_messages;
create policy "order participants send messages"
on public.order_messages for insert
to authenticated
with check (
  sender_id = auth.uid()
  and exists (
    select 1 from public.service_orders o
    where o.id = order_messages.order_id
      and (o.customer_id = auth.uid() or o.selected_worker_id = auth.uid())
  )
);

-- 4) تعليم المقروء: المستلم فقط (الطرف الآخر في نفس الطلب).

drop policy if exists "order recipient marks messages read"
  on public.order_messages;
create policy "order recipient marks messages read"
on public.order_messages for update
to authenticated
using (
  sender_id <> auth.uid()
  and exists (
    select 1 from public.service_orders o
    where o.id = order_messages.order_id
      and (o.customer_id = auth.uid() or o.selected_worker_id = auth.uid())
  )
)
with check (
  sender_id <> auth.uid()
  and exists (
    select 1 from public.service_orders o
    where o.id = order_messages.order_id
      and (o.customer_id = auth.uid() or o.selected_worker_id = auth.uid())
  )
);

-- 5) منع تعديل محتوى الرسالة أو مرسلها أو الطلب المرتبط:
--    التحديث المسموح هو حالة القراءة فقط.

create or replace function public.guard_order_message_update()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.order_id is distinct from old.order_id
     or new.sender_id is distinct from old.sender_id
     or new.text is distinct from old.text
     or new.media_path is distinct from old.media_path
     or new.created_at is distinct from old.created_at then
    raise exception 'لا يجوز تعديل محتوى الرسالة';
  end if;
  return new;
end;
$$;

drop trigger if exists order_messages_content_guard on public.order_messages;
create trigger order_messages_content_guard
  before update on public.order_messages
  for each row execute function public.guard_order_message_update();

-- 2026-12-06: إعادة إعمار ما طُبق حياً 21/10/2026 — إتاحة Realtime
-- لجدول الرسائل: اشتراك الصفحة مفلتر بـ order_id، والصفوف تخضع لـ RLS
-- فلا تصل إلا الرسائل المصرح بها للمشترك. الكتلة شرطية (idempotent)
-- فلا تفشل إن كان الجدول مضافاً من قبل.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = 'order_messages'
     ) then
    alter publication supabase_realtime add table public.order_messages;
  end if;
end
$$;
