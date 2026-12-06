-- 024: إصلاح قبول العرض — casts صحيحة لأنواع enum.
--
-- إعادة إعمار 2026-12-06 لما اكتُشف حياً 20/10/2026 أثناء رحلة E2E:
--
--   column "status" is of type offer_status but expression is of type text
--   code: 42804
--
-- القاعدة الحية تستخدم أنواع enum (offer_status / order_status) بينما
-- ملفات المستودع كتبت الأعمدة نصياً. الدالة القديمة عيّنت 'accepted'
-- كنص ففشلت على المخطط الحي.
--
-- هذا الإصدار يعيد بناء accept_service_offer بحيث يعمل على المخططين:
-- نصّي (كما في ملفات المستودع) أو enum (كما في القاعدة الحية) — يكتشف
-- النوع عبر pg_catalog وينشئ الدالة بالشكل المناسب.

do $$
declare
  v_offer_enum  boolean;
  v_order_enum  boolean;
begin
  select exists (
    select 1 from pg_catalog.pg_type t
    join pg_catalog.pg_namespace n on n.oid = t.typnamespace
    where t.typname = 'offer_status' and n.nspname = 'public'
  ) into v_offer_enum;

  select exists (
    select 1 from pg_catalog.pg_type t
    join pg_catalog.pg_namespace n on n.oid = t.typnamespace
    where t.typname = 'order_status' and n.nspname = 'public'
  ) into v_order_enum;

  if v_offer_enum then
    -- مخطط enum: عيّن الحالات بـ cast صريح إلى offer_status.
    execute $fn$
      create or replace function public.accept_service_offer(
        p_order_id uuid,
        p_offer_id uuid
      )
      returns public.service_orders
      language plpgsql
      security definer
      set search_path = public
      as $body$
      declare
        v_order public.service_orders;
        v_offer public.service_offers;
      begin
        select * into v_order
        from public.service_orders
        where id = p_order_id
          and customer_id = auth.uid()
        for update;

        if v_order.id is null then
          raise exception 'order_not_found_or_not_owned';
        end if;

        select * into v_offer
        from public.service_offers
        where id = p_offer_id
          and order_id = p_order_id
          and status = 'pending'::public.offer_status;

        if v_offer.id is null then
          raise exception 'offer_not_found_or_unavailable';
        end if;

        if v_order.status not in ('awaiting_offers'::public.order_status, 'offer_selected'::public.order_status) then
          raise exception 'order_not_accepting_offers';
        end if;

        update public.service_offers
        set status = case when id = p_offer_id
                          then 'accepted'::public.offer_status
                          else 'rejected'::public.offer_status end
        where order_id = p_order_id
          and status = 'pending'::public.offer_status;

        update public.service_orders
        set selected_offer_id = p_offer_id,
            selected_worker_id = v_offer.worker_id,
            customer_total = v_offer.total_amount,
            status = 'confirmed'::public.order_status,
            updated_at = now()
        where id = p_order_id
        returning * into v_order;

        insert into public.order_events(order_id, actor_id, from_status, to_status, note)
        values (p_order_id, auth.uid(), 'awaiting_offers', 'confirmed',
                'تم قبول عرض العامل');

        insert into public.notifications(recipient_id, type, title_ar, body_ar, payload)
        values (v_offer.worker_id, 'offer_accepted', 'تم قبول عرضك',
                'قبِل العميل عرضك للطلب، ابدأ التنفيذ',
                jsonb_build_object('order_id', p_order_id, 'offer_id', p_offer_id))
        on conflict do nothing;

        return v_order;
      end;
      $body$;
    $fn$;
  else
    -- مخطط نصّي (ملفات المستودع): النصوص تعمل مباشرة.
    execute $fn$
      create or replace function public.accept_service_offer(
        p_order_id uuid,
        p_offer_id uuid
      )
      returns public.service_orders
      language plpgsql
      security definer
      set search_path = public
      as $body$
      declare
        v_order public.service_orders;
        v_offer public.service_offers;
      begin
        select * into v_order
        from public.service_orders
        where id = p_order_id
          and customer_id = auth.uid()
        for update;

        if v_order.id is null then
          raise exception 'order_not_found_or_not_owned';
        end if;

        select * into v_offer
        from public.service_offers
        where id = p_offer_id
          and order_id = p_order_id
          and status = 'pending';

        if v_offer.id is null then
          raise exception 'offer_not_found_or_unavailable';
        end if;

        if v_order.status not in ('awaiting_offers', 'offer_selected') then
          raise exception 'order_not_accepting_offers';
        end if;

        update public.service_offers
        set status = case when id = p_offer_id then 'accepted' else 'rejected' end
        where order_id = p_order_id
          and status = 'pending';

        update public.service_orders
        set selected_offer_id = p_offer_id,
            selected_worker_id = v_offer.worker_id,
            customer_total = v_offer.total_amount,
            status = 'confirmed',
            updated_at = now()
        where id = p_order_id
        returning * into v_order;

        insert into public.order_events(order_id, actor_id, from_status, to_status, note)
        values (p_order_id, auth.uid(), 'awaiting_offers', 'confirmed',
                'تم قبول عرض العامل');

        insert into public.notifications(recipient_id, type, title_ar, body_ar, payload)
        values (v_offer.worker_id, 'offer_accepted', 'تم قبول عرضك',
                'قبِل العميل عرضك للطلب، ابدأ التنفيذ',
                jsonb_build_object('order_id', p_order_id, 'offer_id', p_offer_id))
        on conflict do nothing;

        return v_order;
      end;
      $body$;
    $fn$;
  end if;
end;
$$;

revoke execute on function public.accept_service_offer(uuid, uuid) from public;
grant execute on function public.accept_service_offer(uuid, uuid) to authenticated;
