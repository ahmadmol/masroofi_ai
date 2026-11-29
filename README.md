# مصروفي AI — Masroofi AI

> **English summary** — Masroofi AI is an offline-first personal finance app for the Syrian market, built with Flutter.
> It covers accounts, transactions, budgets, debts, obligations and reports, with Arabic voice entry using on-device
> speech recognition (sherpa-onnx), integer-based money handling for the new Syrian pound, encrypted backup and restore,
> and a tamper-evident local event log.
>
> **Stack:** Flutter · Dart · Riverpod 3 · go_router · Clean Architecture (domain / data / presentation) · Firebase Messaging · 66 test files.
> **Status:** under active development.

تطبيق إدارة مالية ومصاريف شخصية ذكي موجه للسوق السوري، مبني بالكامل باستخدام Flutter بنمط Clean Architecture وتخزين محلي آمن ومحمي بدون قواعد بيانات تقليدية أو خوادم وسيطة، ومعالجة دقيقة للعملة السورية وفق المرسوم التشريعي رقم 293 لعام 2025.

يستخدم الإصدار ‎1.0.0+13 الليرة السورية الجديدة ويضيف الإدخال بجملة مع مراجعة قبل الحفظ. يجمع [تقرير الإصدار](docs/PRODUCT_UPGRADE_1_0_0_13.md) نتائج الاختبارات وقياس الصوت على الهاتف وملفات التسليم.

---

## الميزات المنجزة — المرحلة 1 (Script 01: Foundation & Architecture)

- **معمارية هندسية رصينة (Clean Architecture & Riverpod 3.5):**
  - فصل كامل للطبقات (Domain, Data, Presentation).
  - توجيه متقدم باستخدام `GoRouter` وشريط تنقل سفلي متكيف مع زر إدخال صوتي مركزي.
  - دعم كامل للغة العربية والاتجاه من اليمين لليسار (RTL).
- **نظام الحسابات المالية الدقيق (Decree 293 / 2025):**
  - وحدة التخزين الحسابية: `newSypQirsh` كأعداد صحيحة `int` قطعية، ومنع استخدام الحسابات العائمة `double`.
  - تحويل فوري ودقيق بين الليرة القديمة والجديدة بنسبة `100:1`.
  - الليرة الجديدة في الواجهات والتقارير، مع معادل قديم عند الحاجة إلى مرجع للتحويل.
- **نظام تخزين محلي آمن وفوري (Zero Database Architecture):**
  - تخزين الإعدادات ذريًا عبر `AtomicJsonFile` باستخدام تقنية استبدال الملفات المؤقتة والنسخ الاحتياطية `.bak`.
  - سجل أحداث لا يقبل التعديل `LocalEventStore` بتنسيق JSONL مع بصمة رقمية متعاقبة `SHA-256 canonical hashing` لضمان صحة البيانات وسهولة استرجاعها.
- **نظام تصميم عصري ومتكامل (Material 3 + Liquid Glass):**
  - لوحة ألوان دافئة ومريحة تدعم الوضع الفاتح والداكن وتفضيلات النظام.
  - طبوغرافيا عربية احترافية تعتمد خط Cairo وتتكيف مع إعدادات تكبير الخط الخاصة بنظام التشغيل.
  - مكونات واجهة قابلة لإعادة الاستخدام: `AppCard`, `LiquidGlass`, `AppButton`, `AppTextField`, `AppEmptyState`, `AppStatCard`.
- **تجربة استخدام متكاملة بدون بيانات زائفة:**
  - شاشات تهيئة (Onboarding) من 3 خطوات توضح الخصوصية والعملة وتسمح بإدخال مسودة الرصيد.
  - شاشة رئيسية (Dashboard) وشاشات المحافظ، وسجل العمليات، والتقارير، والإعدادات، بحالات فارغة صادقة وشفافة.
  - حماية كاملة للخصوصية دون طلب أية صلاحيات حساسة في هذه المرحلة.

---

## متطلبات التشغيل

- **Flutter SDK:** 3.44.5 أو أحدث
- **Dart SDK:** 3.12.2 أو أحدث
- **نظام التشغيل المدعوم للإنتاج:** Android (API 26+)

في نسخة مستنسخة حديثًا، انسخ `lib/firebase_options.dart.example` إلى `lib/firebase_options.dart` ثم نفّذ `flutter pub get`. تكفي القيم التجريبية لاختبارات Flutter ولبناء `qa`. لبناء `prod`، استعد إعداد FlutterFire الفعلي وملف `android/app/src/prod/google-services.json` من مصدرهما المحلي.

تقارير الاختبارات المكتوبة موجودة في `docs/`. مخرجات التشخيص الخام وصور الهاتف وملفات التصدير المشار إليها في بعض التقارير محفوظة محليًا.

---

## التحقق وتشغيل الاختبارات

### 1. فحص جودة الكود
```bash
flutter analyze
```
*(النتيجة الحالية: 0 أخطاء، 0 تحذيرات)*

### 2. تشغيل حزمة الاختبارات الشاملة (Unit & Widget Tests)
```bash
flutter test
```
اجتاز الإصدار ‎+13 ‏245 اختباراً، مع تخطي اختبار تنزيل شبكي مشروط في التشغيل الافتراضي.

### 3. بناء نسخة التجربة (Debug APK)
```bash
flutter build apk --debug --flavor qa --target lib/main_qa.dart
```
الملف الناتج هو `build\app\outputs\flutter-apk\app-qa-debug.apk`.

### 4. تشغيل التطبيق
```bash
flutter run --flavor qa --target lib/main_qa.dart
```

لبناء الإنتاج استخدم `flutter build apk --release --flavor prod`. راجع [بروتوكول الهاتف الحقيقي](tool/device/README.md) قبل تثبيت أي APK.

---

## وثائق المشروع (Documentation)

- [`docs/01_Foundation_Architecture_Design_System.md`](docs/01_Foundation_Architecture_Design_System.md) — مواصفات المرحلة الأولى
- [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) — المعمارية البرمجية وهيكل المجلدات
- [`docs/DESIGN_SYSTEM.md`](docs/DESIGN_SYSTEM.md) — نظام التصميم والألوان والخطوط والمكونات
- [`docs/MONEY_POLICY.md`](docs/MONEY_POLICY.md) — قواعد وقوانين الحسابات المالية وعملة الليرة السورية
- [`docs/LOCAL_STORAGE_FORMAT.md`](docs/LOCAL_STORAGE_FORMAT.md) — مواصفات التخزين الذري وسجل الأحداث المشفر
- [`docs/QA_SCRIPT_01.md`](docs/QA_SCRIPT_01.md) — تقرير الفحص والتدقيق وضمان الجودة
- [`docs/SCRIPT_01_HANDOFF.md`](docs/SCRIPT_01_HANDOFF.md) — وثيقة التسليم والعقود الهندسية للمرحلة 2
