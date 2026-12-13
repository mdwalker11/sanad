# Sanad — Development Status

آخر تحديث: 07/12/2026 — بعد commit `dd84266` (CI أخضر run #7)

## البيئة الفعلية (مقاسة، لا مفترضة)

| المكوّن | الحالة |
|---|---|
| Flutter | 3.47.4 stable — `/opt/data/tools/flutter` |
| Android SDK | 36 + JDK 17 — `/opt/data/tools` |
| Gradle | 9.3.1 (wrapper) — استخدم `--no-daemon` عند الحاجة |
| Supabase | `vpryzkqoxygrqxrluvpj` — مستعاد 06/12، متحقق حياً 07/12، PostgreSQL 17.6، eu-west-1 |
| iOS | غير متاح (لا macOS/Xcode) |

## التحقق الحالي (07/12/2026)

```text
$ flutter analyze            → No issues found! (التطبيق)
$ flutter test               → 159/159 All tests passed! (التطبيق)
$ flutter build apk --debug  → ✓ (159MB)
$ flutter build web --release (بمفاتيح فحص) → ✓ Built build/web (130s)
admin_dashboard: analyze=0 · test 6/6 · build web ✓
GitHub Actions CI run #7 (أول تشغيل أخضر كامل): الوظيفتان معاً ✓
```

## قاعدة البيانات — الحالة الحية (تحقق REST فعلي 07/12)

- المخطط الحي مطابق للمستودع حتى migration 020 — كل الجداول موجودة:
  worker_documents · order_messages · admin_audit_log · wallet_ledger ·
  worker_wallets · wallet_withdrawals (وبها بيانات حقيقية مثل فئات الخدمات).
- migrations **021/022 غير مطبقتين حياً** (دوال operator_* غير موجودة).
- 023/024 idempotent — آمنة للتطبيق المتكرر.
- درس سبتمبر ما زال قائماً: migration مكتوب ≠ migration مطبَّق — تحقق دائماً.

## مزالج موثّقة (من سبتمبر — ما زالت صالحة)
1. سطح الاختبار الافتراضي 800×600 — كبّر `tester.view.physicalSize` قبل `pumpWidget`.
2. `super.key` يستقر على الـ widget الخارجي لا على `ListTile` الذي يبنيه.
3. اختبار الظهور لا يكشف زراً ميتاً — لا بد من `tester.tap()` وفحص `onTap != null`.
4. migration مكتوب ≠ migration مطبَّق — تحقّق من `pg_proc`/`pg_tables`.
5. `kotlin {}` بلا `id("org.jetbrains.kotlin.android")` في `plugins` = بناء فاشل رغم اختبارات خضراء.
6. NDK: ثبّت `28.2.13676358` صراحةً بدل `flutter.ndkVersion`.
7. (جديد 07/12) job التطبيق في CI يحلل ملفات admin_dashboard دون حلّ الحزمة — استثنِ الدليل في `analysis_options.yaml`.

## غير محقَّق منه بصراحة
- لا اختبار على جهاز Android حقيقي — Firebase Test Lab متاح (`sanad-509317`) عند الحاجة.
- لا اختبار end-to-end للتسجيل من الواجهة.
- البناء بالإنتاج يتطلب `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...`.

## الأولويات التالية
1. تطبيق 021-024 حياً والتحقق بفحص rpc.
2. نشر لوحة الإدارة (GitHub Pages).
3. الأيقونة والاسم العربي ← رفع الصور ← FCM ← keystore/سياسة الخصوصية/versionCode ← Play.
