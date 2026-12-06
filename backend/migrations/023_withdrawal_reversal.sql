-- 023: إصلاح قيد انعكاس حجز السحب — نوع قيد مستقل withdrawal_reversal.
--
-- إعادة إعمار 2026-12-06 لما اكتُشف وطُبق حياً 19/10/2026 قبل الاختبار:
-- كان قيد عكس الحجز يستخدم نوع القيد الفريد نفسه (withdrawal_hold)، ما قد
-- يمنع الصرف عند التكرار لأن الفهرس الفريد (withdrawal_id, entry_type)
-- يرفض قيدين بنفس النوع لنفس السحب.
--
-- في إعادة الإعمار هذه، Migration 020 تحتوي النوع المستقل من البداية؛
-- هذا الملف يضمن التطابق مع القاعدة الحية بأمان (idempotent): يوسّع قيد
-- CHECK بأنواع القيود، ويعيد بناء الفهارس الفريدة بالشكل الموثق، ويصحح
-- أي قيود انعكاس قديمة كانت مسجلة بنوع خاطئ.

-- 1) ضمان أن نوع withdrawal_reversal مسموح في قيد CHECK
--    (تعديل الشرط لا يُدعم مباشرة — نحذف ونعيد إنشاء القيد بأمان).
alter table public.wallet_ledger drop constraint if exists wallet_ledger_entry_type_check;
alter table public.wallet_ledger add constraint wallet_ledger_entry_type_check
  check (entry_type in
    ('earning', 'withdrawal_hold', 'withdrawal_reversal', 'withdrawal_paid'));

-- 2) الفهارس الفريدة الموثقة (قيد earning واحد لكل تسوية، وقيدين
--    مختلفين فقط — hold وreversal وpaid — لكل سحب).
create unique index if not exists wallet_ledger_earning_unique
  on public.wallet_ledger (settlement_id)
  where entry_type = 'earning' and settlement_id is not null;

create unique index if not exists wallet_ledger_withdrawal_type_unique
  on public.wallet_ledger (withdrawal_id, entry_type)
  where withdrawal_id is not null;

-- 3) تصحيح البيانات التاريخية إن وُجدت: أي انعكاس سُجل بنوع withdrawal_hold
--    لسحب له قيد hold أصلي يُنقل إلى withdrawal_reversal.
update public.wallet_ledger reversal
set entry_type = 'withdrawal_reversal'
from (
  select distinct on (withdrawal_id) withdrawal_id, id
  from public.wallet_ledger
  where entry_type = 'withdrawal_hold' and withdrawal_id is not null
  order by withdrawal_id, created_at desc
) latest_hold
join public.wallet_ledger original
  on original.withdrawal_id = latest_hold.withdrawal_id
 and original.id <> latest_hold.id
 and original.entry_type = 'withdrawal_hold'
where reversal.id = latest_hold.id;
