# تحقق Android في Script 01

يُنفّذ التحقق الميداني على هاتف حقيقي، في نكهة `qa` ومعرّفها `com.masroofi.masroofi_ai.qa`. النكهة تعرض شارة QA وتعمل دون إشعارات Firebase. تُنشأ بيانات اصطناعية عند الإقلاع الأول للدفتر الفارغ، بعد التحقق من معرّف الحزمة الفعلي.

```powershell
adb devices -l
flutter build apk --debug --flavor qa --target lib/main_qa.dart --dart-define=QA_FIXTURE=small
adb install -r build/app/outputs/flutter-apk/app-qa-debug.apk
flutter build apk --release --flavor prod
```

خيارات `QA_FIXTURE` هي `empty` و`small` و`medium` و`large` و`obligations` و`storage`. لكل سيناريو دفتر وإعدادات ومسودات خاصة، مع استمرار `small` في استخدام دفتر QA الأول لبروفات التحديث. عند تبديل السيناريو يُحمّل التطبيق مساحة البيانات المختارة ويحتفظ ببيانات السيناريوهات الأخرى. مدخل الإنتاج هو `lib/main.dart`.

لاختبار الانقطاع استخدم `QA_FIXTURE=obligations` مع `--dart-define=QA_INTERRUPT_OBLIGATION_MARK=true`. ينهي بناء QA العملية مرة واحدة بعد حفظ المصروف وقبل تعليم الالتزام، ويسجل علامة في مجلد السيناريو كي يكتمل الدفع بعد إعادة الفتح. يضيف `QA_FIXTURE=storage` ملفات اصطناعية لخيار التنظيف اليدوي. [خطوات ونتائج الهاتف](../../docs/evidence/script01/payment-recovery/README.md)

استخرج معرّف كل APK وشهادته قبل التثبيت باستخدام `aapt2 dump badging` و`apksigner verify --print-certs`. نفّذ تحديث الإنتاج فقط بعد بروفة QA ومعاينة النسخة الداخلية أو نسخة SAF المعتمدة، وبالشهادة نفسها وإصدار بناء أعلى. قارن تقرير سلامة الدفتر قبل التحديث وبعده.

أوامر إزالة التطبيق أو مسح بياناته أو الكتابة المباشرة إلى مخزن الإنتاج ممنوعة. تجارب الاستعادة والأداء والصوت واللقطات من QA ببيانات اصطناعية. لا تستخدم محاكياً.
