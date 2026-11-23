# تقرير ضمان الجودة والاختبارات الشاملة المحدّث (QA Report) - Script 02 Final Acceptance Gate

## 1. ملخص الفحص الشامل
- **flutter analyze:** ناجح تماماً (0 errors, 0 warnings, 0 hints في 7.5 ثوانٍ).
- **flutter test:** ناجح بنسبة 100% (56 اختباراً مرت بنجاح دون أي إخفاق أو تخطٍ).
- **flutter build apk --debug:** تم البناء بنجاح كامل في `build/app/outputs/flutter-apk/app-debug.apk`.
- **حالة الجهاز الحقيقي المتصل (Physical Device Audit):**
  - تم تنفيذ فحص `adb devices -l` و `flutter devices` و `adb mdns services`.
  - مخرجات الأمر الحقيقية:
    ```text
    List of devices attached
    emulator-5570          device product:sdk_gphone64_x86_64 model:sdk_gphone64_x86_64 device:emu64xa transport_id:6
    ```
  - لا يوجد جهاز أندرويد حقيقي متصل حالياً عبر USB أو Wi-Fi ADB.
  - تطبيقاً للتعليمات الصارمة والنزاهة البرمجية: **يُحظر منعاً باتاً استخدام المحاكي (Emulator) كبديل عن الهاتف الحقيقي**.
  - ملف الحزمة الأحدث جاهز تماماً للتثبيت الفوري دون مسح البيانات عبر:
    `adb -d install -r build/app/outputs/flutter-apk/app-debug.apk`

---

## 2. جدول نتائج الاختبارات الآلية المثبتة (56 اختباراً ناجحاً)

| مسار الاختبار | عدد الاختبارات الفعلي | النتيجة |
|---|---|---|
| `test/core/ledger/ledger_projection_test.dart` | 4 | PASS |
| `test/core/money/money_amount_test.dart` | 7 | PASS |
| `test/core/money/money_formatter_parser_test.dart` | 11 | PASS |
| `test/core/storage/atomic_json_file_test.dart` | 9 | PASS |
| `test/core/storage/local_event_store_test.dart` | 11 | PASS |
| `test/features/settings/app_settings_repository_test.dart` | 5 | PASS |
| `test/features/transactions/transactions_repository_test.dart` | 5 | PASS |
| `test/features/ui/dashboard_and_components_test.dart` | 1 | PASS |
| `test/features/ui/design_system_components_test.dart` | 1 | PASS |
| `test/features/ui/onboarding_navigation_test.dart` | 1 | PASS |
| `test/widget_test.dart` | 1 | PASS |
| **المجموع الفعلي الدقيق** | **56 اختباراً** | **ناجحة 100% (All tests passed)** |

---

## 3. تدقيق `AtomicJsonFile.read` وسلامة ملف الإعدادات
1. **معالجة الملف الفارغ والتالف:**
   - تم تعديل `AtomicJsonFile.read()` بحيث لا يُعامل الملف الأساسي الموجود إذا كان فارغاً (0 بايت أو مسافات بيضاء) كأول تشغيل (`null`).
   - في حال وجود ملف فارغ أو تالف:
     - يتم أولاً فحص وجود النسخة الاحتياطية `.bak`.
     - إذا كانت النسخة الاحتياطية صالحة وغير فارغة، تُستعاد البيانات تلقائياً وتُرمم النسخة الأساسية بأمان عبر ملف مؤقت `.restore.tmp`.
     - إذا لم توجد نسخة احتياطية صالحة وكان الملف موجوداً وفارغاً/تالفاً، يتم رمي `CorruptDataFailure` صراحة، ولا يعاد `null`، مما يمنع توجيه المستخدم لشاشة التهيئة الأولى (Onboarding) أو تصفير إعداداته.
   - يعاد `null` فقط وفقط عند غياب الملف الأساسي والنسخة الاحتياطية معاً (`!file.exists() && !_backupFile.exists()`) وهو سيناريو التثبيت الجديد كلياً.
2. **اختبارات الانحدار المضافة:**
   - اختبار `وجود ملف إعدادات فارغ لا يعامل كأول تشغيل ويرمي CorruptDataFailure عند غياب النسخة الاحتياطية`.
   - اختبار `استعادة البيانات بأمان من النسخة الاحتياطية عند وجود ملف أساسي فارغ`.
   - اختبار `رمي CorruptDataFailure إذا كان كل من الملف الأساسي والنسخة الاحتياطية فارغين أو تالفين`.
   - اختبارين مماثلين في `app_settings_repository_test.dart` على مستوى المستودع.

---

## 4. تدقيق عقود عدم التكرار (Idempotency) للمرحلة الثالثة (Script 03)
1. **عقد التسجيل الصوتي متعدد الحركات (Multi-Candidate Voice Contract):**
   - تم إنشاء العقد الموحد في `lib/core/ledger/idempotency_keys.dart`:
     `IdempotencyKeys.voiceTransaction(captureId: captureId, candidateId: candidateId)`
     بصيغة محددة: `voice:<captureId>:<candidateId>`
   - يتيح هذا العقد لمقطع صوتي واحد استخراج عدة حركات مالية (مثل: "اشتريت خضرة بألفين ولحمة بخمس آلاف")، حيث يكون `captureId` مشتركاً بينما `candidateId` فريد لكل حركة مرشحة.
   - يضمن العقد تسجيل كافة المرشحين دون تصادم.
2. **منع التكرار عند إعادة المحاولة (Retry Safety):**
   - عند إعادة إرسال نفس المرشح بنفس المفتاح `voice:<captureId>:<candidateId>`، يتحقق `LocalEventStore` من الفهرس `_idempotencyIndex` ويعيد نفس الحدث المالي المسجل مسبقاً دون إضافة أي حدث جديد إلى الدفتر ودون التأثير على الأرصدة.
   - تم تعديل `TransactionsRepository.recordTransaction` لتعيد `Future<String>` يحمل معرف الحركة الفعلي (`transactionId`) سواء في الإنشاء الأول أو عند إعادة المحاولة المحمية بـ Idempotency.
3. **اختبار الانحدار المضاف:**
   - اختبار متكامل في `test/features/transactions/transactions_repository_test.dart` يثبت عملياً تسجيل حركتين مستقلتين من نفس جلسة الصوت، ومنع تكرارهما عند إعادة المحاولة المتكررة.

---

## 5. حالة الاختبار الميداني على الهاتف الحقيقي
- **حالة الاتصال:** الهاتف الحقيقي غير متصل حالياً بـ ADB (المتاح فقط: `emulator-5570`).
- **الموقف الإجرائي:** احتراماً لأمر المستخدم الصارم بعدم استخدام المحاكي، ووفقاً لمبادئ النزاهة الهندسية، تم إيقاف الاختبارات الميدانية وانتظار وصل الهاتف الحقيقي عبر الكابل أو Wi-Fi.
- **الإجراء التالي للمستخدم:**
  1. وصل هاتف Android بالكمبيوتر والتأكد من تفعيل تصحيح أخطاء USB (`USB Debugging`).
  2. تثبيت الحزمة المعدة دون مسح البيانات:
     ```bash
     adb -d install -r build/app/outputs/flutter-apk/app-debug.apk
     ```
  3. التحقق الميداني من سيناريوهات: (إنشاء مصروف، إنشاء دخل، إنشاء تحويل بين حسابين، تعديل حركة، حذف حركة ناعماً، إعادة تشغيل التطبيق والتأكد من استمرار كامل البيانات والتصميم).
