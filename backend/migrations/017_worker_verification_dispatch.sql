-- Sanad worker verification & safe dispatch (restored 2026-12-06)
-- الأصلية كُتبت 08/10/2026 ولم تُرفع إلى GitHub ولم تُطبق على Supabase الحي
-- (timeout HTTP 544 يومها) — وهذه إعادة بناء من توثيق المحادثة.
-- كل الأوامر idempotent.

-- 1) وثائق العامل في قاعدة البيانات: العامل يرفع ويقرأ وثائقه فقط.

drop policy if exists "workers insert own documents" on public.worker_documents;
create policy "workers insert own documents"
on public.worker_documents for insert
to authenticated
with check (worker_id = auth.uid());

drop policy if exists "workers read own documents" on public.worker_documents;
create policy "workers read own documents"
on public.worker_documents for select
to authenticated
using (
  worker_id = auth.uid()
  or public.is_operator()
);

-- 2) المشرف يراجع الوثائق ويحدّث حالة المراجعة وبياناتها.

drop policy if exists "operators review worker documents"
  on public.worker_documents;
create policy "operators review worker documents"
on public.worker_documents for update
to authenticated
using (public.is_operator())
with check (public.is_operator());

-- 3) Trigger أمني: يمنع العامل من تعديل صاحب الوثيقة أو مسار التخزين أو
--    نوع الوثيقة أو حالة المراجعة أو بياناتها.

create or replace function public.guard_worker_document_update()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if public.is_operator() then
    return new;
  end if;
  if new.worker_id is distinct from old.worker_id
     or new.document_type is distinct from old.document_type
     or new.storage_path is distinct from old.storage_path
     or new.status is distinct from old.status
     or new.reviewed_by is distinct from old.reviewed_by
     or new.reviewed_at is distinct from old.reviewed_at then
    raise exception 'لا يجوز تعديل بيانات وثيقة العامل';
  end if;
  return new;
end;
$$;

drop trigger if exists worker_documents_tamper_guard
  on public.worker_documents;
create trigger worker_documents_tamper_guard
  before update on public.worker_documents
  for each row execute function public.guard_worker_document_update();

-- 4) فهارس لتحسين البحث والمراجعة.

create index if not exists worker_documents_worker_idx
  on public.worker_documents(worker_id, created_at desc);
create index if not exists worker_documents_status_idx
  on public.worker_documents(status);

-- 5) سياسات Storage لوثائق العامل: المسار worker_id/type/file.ext
--    لا يمر عبر سياسات وسائط الطلب (المجلد الثاني ليس uuid طلب).

drop policy if exists "sanad media worker documents read" on storage.objects;
create policy "sanad media worker documents read"
on storage.objects for select
to authenticated
using (
  bucket_id = 'sanad-media'
  and (storage.foldername(name))[1] <> ''
  and (storage.foldername(name))[2] in ('identity', 'qualification', 'license')
  and (
    (storage.foldername(name))[1] = auth.uid()::text
    or public.is_operator()
  )
);

drop policy if exists "sanad media worker documents upload" on storage.objects;
create policy "sanad media worker documents upload"
on storage.objects for insert
to authenticated
with check (
  bucket_id = 'sanad-media'
  and (storage.foldername(name))[1] = auth.uid()::text
  and (storage.foldername(name))[2] in ('identity', 'qualification', 'license')
);

-- 5-ب) تحصين سياسات وسائط الطلب القائمة: المجلد الثاني قد لا يكون uuid
--    (مسارات وثائق العامل) — نتحقق من الشكل قبل التحويل حتى لا يفشل
--    تقييم السياسة على المسارات الأخرى.

drop policy if exists "sanad media participants read" on storage.objects;
create policy "sanad media participants read"
on storage.objects for select
to authenticated
using (
  bucket_id = 'sanad-media'
  and (storage.foldername(name))[1] <> ''
  and (storage.foldername(name))[2] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  and exists (
    select 1 from public.service_orders o
    where o.id = ((storage.foldername(name))[2])::uuid
      and (o.customer_id = auth.uid() or o.selected_worker_id = auth.uid())
  )
);

drop policy if exists "sanad media users upload" on storage.objects;
create policy "sanad media users upload"
on storage.objects for insert
to authenticated
with check (
  bucket_id = 'sanad-media'
  and (storage.foldername(name))[1] = auth.uid()::text
  and (storage.foldername(name))[2] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  and exists (
    select 1 from public.service_orders o
    where o.id = ((storage.foldername(name))[2])::uuid
      and (o.customer_id = auth.uid() or o.selected_worker_id = auth.uid())
  )
);

-- 6) RPC مطابقة آمنة: يعيد العاملين المؤهلين لطلب معين، ولا يستدعيه إلا
--    مشرف أو Operator.

create or replace function public.get_eligible_workers_for_order(
  p_order_id uuid
)
returns table (
  worker_id uuid,
  bio text,
  years_experience integer,
  rating numeric,
  completed_orders integer
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.is_operator() then
    raise exception 'هذه العملية متاحة للمشرفين فقط';
  end if;

  return query
  select
    wp.user_id,
    wp.bio,
    wp.years_experience,
    wp.rating,
    wp.completed_orders
  from public.worker_profiles wp
  join public.profiles p on p.id = wp.user_id
  join public.worker_services ws on ws.worker_id = wp.user_id
  join public.service_orders o
    on o.id = p_order_id
   and o.service_id = ws.service_id
  where
    -- معتمد فقط
    wp.verification_status = 'approved'
    -- حالة متاحة: حساب نشط
    and p.status = 'active'
    -- يغطي منطقة العميل عند توفر المنطقة
    and (
      o.address_id is null
      or not exists (
        select 1 from public.customer_addresses ca
        where ca.id = o.address_id
          and ca.area_id is not null
      )
      or exists (
        select 1
        from public.customer_addresses ca
        join public.worker_areas wa
          on wa.area_id = ca.area_id
         and wa.worker_id = wp.user_id
        where ca.id = o.address_id
      )
    )
  group by
    wp.user_id, wp.bio, wp.years_experience, wp.rating, wp.completed_orders
  -- الترتيب حسب التقييم ثم الخبرة
  order by wp.rating desc, wp.years_experience desc;
end;
$$;

revoke execute on function public.get_eligible_workers_for_order(uuid)
  from public;
grant execute on function public.get_eligible_workers_for_order(uuid)
  to authenticated;
