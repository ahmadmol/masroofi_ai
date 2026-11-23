# Script 03 — Evidence, 2026-11-16

Gate: **BLOCKED_PHYSICAL_DEVICE**. Human results are not supplied yet.

`human_results.json` contains ten **reference prompts**, with `actual: null`.
Reference prompts, manual text, examples, unit tests and synthetic audio are never ASR evidence.
Keep the raw output even if blank or incorrect. Speak each reference verbatim; record any spoken deviation before scoring.
Record one trial per prompt; document retries separately without cherry-picking.

Fill `actual` only after a real human trial with these fields:

| Field | Meaning |
|---|---|
| source | `physical_android_microphone` |
| humanAttested | Human confirms live speech: boolean |
| rawTranscriptUnedited | Output copied before edits: boolean |
| deviceSerial | `DEVICE_SERIAL` |
| capturedAt | Actual timestamp including timezone |
| appVersion | Installed version, update time and APK identity if available |
| captureId | Actual recording/session ID, or unique observer trial ID clearly prefixed `observer_` |
| airplaneMode | Actual boolean observation, never assumed |
| transcript | Exact ASR text; empty string is a valid failed recognition |
| amountSpokenUnits | Number in the spoken era, or null if absent |
| currency | Actual currency code, or null |
| era | `old`, `new`, or null |
| categoryOrDebt | Actual category name, `debtUnsupported` if explicitly flagged, or null |
| intent | Actual extracted intent, or null |
| amountNewSypQirsh | Actual stored-unit candidate value, or null |
| cleanupAfterCancel / cleanupAfterSave | Observed evidence filename, or null |

Do not manually populate extracted fields from the expected answer. Missing extraction counts as an error for a completed trial. The debt parser currently blocks debt before amount/era extraction; report those actual fields as null, and retain this limitation in the metrics. `نقدي` is an account, not a category.

Set `ANDROID_SERIAL` locally to the physical device serial before running the scorer or snapshot tool. Run `dart run tool/script03_score.dart` from the project root. It calculates corpus WER as `(S+D+I)/N` with word-level Levenshtein distance; ties prefer substitution, then deletion, then insertion. Normalization removes punctuation, tatweel and diacritics, folds alef/ya/ta marbuta, and splits whitespace. It does not expand numbers, replace synonyms or repair ASR. WER may exceed 100%.

Amount accuracy: exact amount in spoken units. Currency accuracy: exact `SYP` plus era. Category accuracy: exact expected category or explicit debt-blocked result. Intent is reported separately. Denominators are the actual human trial count, with coverage out of ten; zero trials produces null/N/A, never 0% or 100%. Automated results do not clear the gate; human sign-off and the remaining physical checks are required.

Read-only physical snapshots: `powershell -NoProfile -ExecutionPolicy Bypass -File tool/script03_device_snapshot.ps1 -Label cancel_01_before` and another unique label after the observed action. Execution policy is scoped to this child process only; no global setting changes. Compare the session WAV's presence before and absence after. An empty directory alone is insufficient. For cancellation, ledger hashes must match. For saving, compare ledger events and allow only the explicitly authorized real transaction; existing records must remain unchanged. Do not save fabricated financial movements in the user's ledger. Physical save verification remains pending until a suitable user-authorized transaction is available.

The real download test is opt-in:
`flutter test test/features/voice_capture/model_download_acceptance_test.dart --dart-define=SCRIPT03_NETWORK_QA=true --reporter expanded`
It uses the production manager with a new host temporary directory and retains the download for review. It never selects the installed phone model directory. `model_download.json` is its actual evidence. This is host download verification, not Android UI/download acceptance.

`device_before.txt` contains initial read-only hashes and inventory. `device_after.txt` records that the device disconnected before a final snapshot: no final hashes or cleanup proof were obtained. Test logs establish software behavior only. No emulator, app reset, uninstall, APK install, or other app interaction was performed in this round.
