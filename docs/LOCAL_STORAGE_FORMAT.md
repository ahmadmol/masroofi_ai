# Masroofi AI — Local Storage Format Specification (Script 01)

## 1. Overview
يتبع تطبيق **مصروفي (Masroofi AI)** سياسة صارمة للتخزين المحلي المستقل عن السحابة وعن أي محرك قواعد بيانات خارجي.
جميع البيانات تحفظ كملفات مهيكلة داخل مجلد التطبيق الآمن `Application Support Directory`.

---

## 2. Directory Hierarchy

```
<ApplicationSupportDirectory>/masroofi_storage_v1/
├── settings.json              # إعدادات التطبيق وتفضيلاته
├── settings.json.bak          # النسخة الاحتياطية للإعدادات
├── event-log/                 # سجل الأحداث المالي التراكمي
│   └── segment-000001.jsonl   # مقطع سجل الأحداث (JSON Lines)
└── backups/                   # مجلد النسخ الاحتياطية الشاملة
```

---

## 3. Atomic JSON Storage (`settings.json`)

### 3.1 Serialization Format
```json
{
  "schemaVersion": 1,
  "themeMode": "system",
  "preferredCurrencyEra": "newEra",
  "weekStartsOn": "saturday",
  "reducedMotion": false,
  "onboardingCompleted": true,
  "onboardingDraft": {
    "openingBalanceNewQirsh": 5000000,
    "monthlyBudgetNewQirsh": 20000000
  }
}
```

### 3.2 Atomic Write Guarantee
1. يتم ترميز البيانات كـ JSON مع مسافات بادئة.
2. تكتب البيانات إلى ملف مؤقت `settings.json.tmp` مع استدعاء `flush: true` لضمان كتابتها في وسيط التخزين الفيزيائي.
3. يتم نسخ الملف الحالي إلى `settings.json.bak` كنسخة احتياطية آمنة.
4. يتم استبدال `settings.json` بالملف المؤقت.
5. في حال حدوث أي انقطاع مفاجئ أو تلف في الملف الأساسي، يقوم المحرك تلقائياً باسترجاع البيانات من `settings.json.bak`.

---

## 4. Append-Only Event Store (`LocalEventStore`)

### 4.1 JSONL Format
كل سطر يمثل حدثاً مالياً مستقلاً غير قابل للتعديل (`EventEnvelope`):
```json
{"eventId":"a1b2c3d4-...","streamId":"account-primary","eventType":"TransactionCreated","sequenceNumber":1,"timestamp":"2026-11-15T12:00:00Z","idempotencyKey":"tx-init-001","payload":{"amountQirsh":50000,"category":"food"},"sha256Hash":"7e8f...canonical_hash..."}
```

### 4.2 Security & Integrity Features
- **Canonical JSON SHA-256 Checksum**:
  - يتم حساب البصمة الكانونية للحدث بترتيب مفاتيح أبجدي موحد لضمان ثبات التجزئة الرياضية عبر مختلف المنصات.
- **Strict Monotonic Sequence**:
  - ترقيم تصاعدي صارم (`sequenceNumber = previous + 1`).
  - أي فجوة في الترقيم ترمي استثناء `SequenceGapFailure`.
- **Idempotency**:
  - التحقق من مفتاح التفرد لمنع تكرار تسجيل الحدث نفسه عند محاولات الإرسال المتعددة.
- **Partial Write Recovery**:
  - إذا انتهى الملف بسطر غير مكتمل بسبب انقطاع مفاجئ للكهرباء أو النظام، يتم اقتطاع السطر التالف تلقائياً واستعادة السجل النظيف دون فقد الأحداث السابقة.
