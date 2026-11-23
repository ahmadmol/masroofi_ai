# عقود النطاق لتدفق الصوت والمراجعة (Voice Domain Contracts)
## Masroofi AI — Script 03

**الإصدار:** 1.0.0 (Script 03 Release)  
**الحالة:** معتمد ومنفذ  

---

### 1. آلة حالات التدفق الصوتي (Voice Flow State Machine)

تم بناء التدفق على شكل آلة حالات صارمة (`VoiceFlowStage`) لا تسمح بالقفز أو التخطي العشوائي، وتمنع حفظ أي سجل في الدفتر دون مراجعة بشرية مؤكدة:

```mermaid
stateDiagram-v2
    [*] --> Idle: البداية
    Idle --> Recording: startRecording() [مع إذن الميكروفون]
    Idle --> PermissionDenied: رفض إذن الميكروفون
    Idle --> PermissionPermanentlyDenied: رفض دائم من إعدادات النظام
    Idle --> EditingTranscript: switchToManualTextInput() [بدء فوري]
    
    Recording --> Paused: pauseRecording()
    Paused --> Recording: resumeRecording()
    Recording --> Idle: cancelRecording() [حذف الملف فوراً]
    
    Recording --> Transcribing: stopRecording()
    Transcribing --> EditingTranscript: تفريغ أو تحويل للمحرر الشفاف
    
    EditingTranscript --> Parsing: parseTranscript()
    Parsing --> ReviewingCandidates: استخراج المرشحات المالية (1-10)
    
    ReviewingCandidates --> Committing: commitCandidates() [بعد موافقة المستخدم]
    Committing --> Committed: ترحيل للدفتر + حذف الصوت
    
    ReviewingCandidates --> EditingTranscript: تعديل النص وإعادة التحليل
    ReviewingCandidates --> Idle: reset()
    Committed --> Idle: العودة أو انتهاء العملية
```

---

### 2. عقد كيان المرشح المالي (`ExtractionCandidate`)

```dart
class ExtractionCandidate {
  final String candidateId;             // معرّف فريد للقطعة المستخرجة (cand_xxx)
  final String captureId;               // معرّف جلسة الصوت الأصلية (cap_xxx)
  final String rawFragment;             // المقطع اللغوي الأصلي
  final String normalizedText;          // النص بعد التطبيع الصوتي
  final TransactionIntent intent;       // expense, income, transfer, debtUnsupported, futureObligationUnsupported
  final TransactionType? transactionType; // expense, income, transfer
  final int? amountNewSypQirsh;         // القيمة المالية المحسوبة بالليرة الجديدة (قروش)
  final CurrencyEra enteredCurrencyEra; // الحقبة المنطوقة (قديم / جديد)
  final String? accountId;              // الحساب المالي المصدر
  final String? toAccountId;            // الحساب المالي الوجهة (للتحويل فقط)
  final String? categoryId;             // معرّف التصنيف
  final DateTime occurredAtUtc;         // تاريخ ووقت وقوع الحركة
  final CandidateReviewStatus reviewStatus; // ready, needsReview, ignored
  final List<AmbiguityReason> ambiguities; // أسباب الغموض إن وجدت
}
```

---

### 3. عقد عدم التكرار (Idempotency Key Specification)

لضمان سلامة الدفتر ومنع التكرار المالي عند تكرار النقر أو إعادة ترحيل الدفعة:
- **معيار المفتاح:** `voice:<captureId>:<candidateId>`
- **مثال عملي:** `voice:cap_manual_8a2d1f:cand_0`
- **التطبيق البرمجي:**
  ```dart
  IdempotencyKeys.voiceTransaction(captureId, candidateId);
  ```
- **سلوك الدفتر:** إذا استقبل `EventSourcedTransactionsRepository` نفس المفتاح، يُعاد نفس معرف الحركة السابقة (`txId`) دون إنشاء أو تسجيل أي حدث مالي جديد في `LocalEventStore`، وبذلك يظل رصيد الحساب المالي ثابتاً 100%.

---

### 4. حماية Script 04 (Debt & Future Obligation Boundary)
حسب توجيهات الدليل المعماري، لا يتم دعم الديون في المرحلة الحالية (Script 03):
- تُكتشف نصوص الديون («أحمد رجعلي ديني»، «تداينت مية ألف») وتُصنّف بـ `intent = TransactionIntent.debtUnsupported`.
- يُمنع ترحيل هذه الحركات إلى الدفتر ويتم وضع شارة توضيحية للمستخدم: `حركات الديون والالتزامات ستتوفر في مرحلة قادمة`.
