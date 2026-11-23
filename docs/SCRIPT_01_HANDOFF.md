# Masroofi AI — Script 01 Handoff Documentation

> **تاريخ التسليم:** 2026-11-15  
> **الحالة:** مكتمل ومعتمد (PASS 39/39 Tests | 0 Analyzer Warnings | Debug APK Ready)  
> **النطاق:** المرحلة 1 من 5 — Foundation, Architecture, Storage, Design System & App Shell

---

## 1. العقود الهندسية المسلّمة للمرحلة التالية (Contracts for Script 02)

### 1.1 عقد الحسابات المالية ونظام العملة (`MoneyAmount`)
- **الملف:** [`lib/core/money/money_amount.dart`](file:///D:/FlutterProjects/masroofi_ai/lib/core/money/money_amount.dart)
- **الوحدة الحسابية الصارمة:** `newSypQirsh` كعدد صحيح `int` (كل 1 ليرة سورية جديدة = 100 قرش جديد).
- **التحويل التاريخي وفق المرسوم 293 / 2025:** `100 old SYP = 1 new SYP`.
- **ممنوع قطعيًا:** استخدام أرقام عائمة `double` في الحسابات أو الجمع أو الطرح أو تخزين الأرصدة.
- **واجهات البرمجة المتاحة لـ Script 02:**
  - `MoneyAmount.fromNewSyp(int syp, [int qirsh = 0])`
  - `MoneyAmount.fromOldSyp(int oldSyp)`
  - `MoneyAmount.parse(String text, CurrencyDisplayPreference pref)`
  - `amount.format(CurrencyDisplayPreference pref, {bool showDual = true})`
  - `amount.toNewSypUnits()`, `amount.toOldSypUnits()`
  - العمليات الحسابية الآمنة: `+`, `-`, `*`, `~/`, `negate()`, `isPositive`, `isNegative`, `isZero`.

### 1.2 عقد التخزين الآمن وسجل الأحداث (`LocalEventStore`)
- **الملف:** [`lib/core/storage/local_event_store.dart`](file:///D:/FlutterProjects/masroofi_ai/lib/core/storage/local_event_store.dart)
- **الهيكلية:** سجل أحداث لا يقبل التعديل بتنسيق Append-Only JSON Lines (`.jsonl`).
- **المطابقة والأمان:** كل حدث يحتوي على بصمة رقمية متعاقبة `SHA-256 canonical hash` تضمن عدم التلاعب بالسجل.
- **تجهيز Script 02 للأحداث المالية:**
  - يتم استخدام `LocalEventStore.append(DomainEvent event)` لتسجيل كل عملية مالية (مثل: `AccountCreated`, `TransactionRecorded`, `BudgetAssigned`).
  - الأحداث تُكتب آليًا على القرص وتُبث عبر `stream` يمكن لـ State Notifiers في Script 02 الاستماع إليها لإعادة بناء الـ State في الذاكرة (Event Sourcing Projection).

### 1.3 عقد التخزين الذري للإعدادات (`AtomicJsonFile`)
- **الملف:** [`lib/core/storage/atomic_json_file.dart`](file:///D:/FlutterProjects/masroofi_ai/lib/core/storage/atomic_json_file.dart)
- يكتب أولاً في ملف مؤقت `.tmp` ثم يجري تبديل ذري على مستوى نظام التشغيل مع الاحتفاظ بنسخة احتياطية `.bak` لضمان عدم تلف البيانات عند إيقاف التطبيق المفاجئ.

### 1.4 عقد إدارة الحالة (`Riverpod`)
- **إصدار Riverpod:** 3.5.0
- **Providers الجاهزة للاستخدام:**
  - `appSettingsProvider`: حالة الإعدادات التفاعلية (المظهر، العملة الافتراضية، بداية الأسبوع، تقليل الحركة).
  - `currencyDisplayPreferenceProvider`: مراقبة وتحديث عملة العرض في كافة الشاشات لحظيًا.
  - `localEventStoreProvider`: تزويد Repository التخزين بكائن السجل المحلي.
  - `appSettingsRepositoryProvider`: واجهة المستودع لبيانات الإعدادات.

### 1.5 عقد التنقل والهيكل الأساسي (`GoRouter`)
- **الملف:** [`lib/core/routing/app_router.dart`](file:///D:/FlutterProjects/masroofi_ai/lib/core/routing/app_router.dart)
- شاشة البداية والتوجيه: `/onboarding` و `/` (Dashboard).
- `StatefulShellRoute` يغذي 4 تبويبات رئيسية + شاشة الإعدادات:
  - `/` (الرئيسية - Dashboard)
  - `/accounts` (أموالي ومحافظي)
  - `/records` (سجل العمليات)
  - `/reports` (التقارير والإحصاءات)
  - `/settings` (الإعدادات)

### 1.6 عقد نظام التصميم (`Design System`)
- **المكونات الجاهزة للاستخدام في Script 02:**
  - [`AppCard`](file:///D:/FlutterProjects/masroofi_ai/lib/core/design_system/components/app_card.dart): بطاقات بأطراف دائرية 16dp مع دعم أنماط Surface و Outlined و Elevated.
  - [`LiquidGlass`](file:///D:/FlutterProjects/masroofi_ai/lib/core/design_system/components/liquid_glass.dart): تأثير الزجاج السائل المعتمد على BackdropFilter بضبابية وشفافية متدرجة متوافقة مع الأداء.
  - [`AppButton`](file:///D:/FlutterProjects/masroofi_ai/lib/core/design_system/components/app_button.dart): أزرار بأحجام Primary, Secondary, Outlined, Danger وتأثيرات Haptic Feedback وتجاوب مع إعداد تقليل الحركة.
  - [`AppTextField`](file:///D:/FlutterProjects/masroofi_ai/lib/core/design_system/components/app_text_field.dart): حقول إدخال تدعم التوافق الكامل مع RTL وأرقام العملات.
  - [`AppEmptyState`](file:///D:/FlutterProjects/masroofi_ai/lib/core/design_system/components/app_empty_state.dart): حالات العرض الفارغة الصادقة (بدون بيانات وهمية).
  - [`AppStatCard`](file:///D:/FlutterProjects/masroofi_ai/lib/core/design_system/components/app_stat_card.dart): بطاقة إحصاءات مالية تعرض المبالغ بتنسيق متوافق مع خيار العملة.
  - ألوان ونصوص: `AppColors`, `AppTypography` (خط Cairo بأوزان وأحجام قابلة لتكبير النظام), `AppSpacing`, `AppRadius`.

---

## 2. المحظورات والضوابط الصارمة لـ Script 02

1. **منع قواعد البيانات الخارجية نهائيًا:**
   - يمنع استخدام SQLite, Drift, Hive, Isar, Firestore, Realtime Database, Supabase.
   - استمر في نمط التخزين المحلي الآمن عبر `LocalEventStore` و `AtomicJsonFile`.
2. **منع العمليات العائمة للعملة:**
   - يمنع استخدام `double` لحساب الأرصدة أو تسجيل المعاملات في Script 02.
3. **منع البيانات المزيفة أو أزرار الزينة:**
   - كل معاملة أو محفظة تنشأ يجب أن تستند إلى إدخال حقيقي وتخزن في حدث رسمي داخل `LocalEventStore`.
4. **زر الصوت المركزي:**
   - الزر موجود في منتصف الشريط السفلي ويوضح للمستخدم عبر BottomSheet أن الإدخال الصوتي سيفعل في Script 03. يمنع طلب إذن الميكروفون قبل Script 03.

---

## 3. مؤشرات الجودة ومخرجات البناء المعتمدة

- **محلل الكود (`flutter analyze`):**
  - النتيجة: `No issues found!` (0 أخطاء، 0 تحذيرات، 0 تنبيهات).
- **حزمة الاختبارات (`flutter test`):**
  - النتيجة: **39 / 39 اختبارًا ناجحًا (100%)**.
- **ملف الحزمة للتثبيت (`Debug APK`):**
  - المسار: `build\app\outputs\flutter-apk\app-debug.apk`
  - تم البناء والتحقق بنجاح.

---
*تم إعداد هذا التسليم لضمان الانتقال السلس والموثوق لتنفيذ المرحلة الثانية (Script 02: الحسابات، المحافظ، السجلات والميزانيات).*
