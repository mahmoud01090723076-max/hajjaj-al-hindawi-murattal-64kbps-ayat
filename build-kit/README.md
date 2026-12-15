# حزمة العامل — مصحف حجاج الهنداوي آية بآية

حزمة كاملة تشغّل الپایپلاين على أي سورة من غير أي إعداد إضافي.

## المحتويات

```
build-kit/
  scripts/               الپایپلاين كامل + البوابات (17 سكربت)
  METHOD.md              طريقة العمل بالتفصيل: المراحل، الحالات المسموحة، القاعدة الحاكمة
  source_manifest.json   بصمة كل ملف مصدر (الاسم، الحجم، md5، المدة) لـ١١٤ سورة
  README.md              الملف ده
```

## قبل ما تبدأ

1. الماستر لازم يكون موجود في مجلد واحد اسمه `src/`، وفيه `NNN.mp3` لكل سورة (٣ خانات، صفر بادئ).
2. النص القرآني `reference/uthmani.json` (المذكور تحت في «الملفات المرجعية») وبيتمرّر بـ`--text`.
3. `ffmpeg` و`ffprobe` على الـPATH، و`faster-whisper` (موديل `small`، `compute_type=int8`).

## الأوامر بالحرف

```bash
# سورة قصيرة/متوسطة (أقل من ١٠ دقايق صوت) — كاملة
cd scripts
python3 align_surah.py   --surah NNN --audio ../src --text uthmani.json --out ../build/NNN --no-watermark
python3 gap_audit.py     --surah NNN --audio ../src --text uthmani.json --out ../build/NNN
python3 loop_fix.py      --surah NNN --audio ../src --text uthmani.json --out ../build/NNN
python3 boundary_fix.py  --surah NNN --audio ../src --text uthmani.json --out ../build/NNN
python3 basmala_split.py --surah NNN --audio ../src --text uthmani.json --out ../build/NNN
python3 madd_pass.py     --surah NNN --audio ../src --text uthmani.json --out ../build/NNN
python3 round_trip_check.py --surah NNN --audio ../src --text uthmani.json --out ../build/NNN
python3 tail_trim.py     --surah NNN --audio ../src --text uthmani.json --out ../build/NNN
python3 silence_trim.py  --surah NNN --audio ../src --out ../build/NNN

# بوابة المدد — إلزامية قبل أي رفع
python3 duration_gate.py --build ../build --surahs NNN
```

**الترتيب إلزامي كما هو.** `boundary_fix` لازم يشتغل **قبل** `basmala_split` (بيرفض بعد ما ملف البسملة يتعمل)، و`madd_pass` بعد البسملة، والـ`round_trip_check` بعد `madd_pass`، والبوابة في الآخر.

## السور الطوال (> ١٠ دقايق صوت): لازم مسار القطع

`align_surah` بيفرّغ السورة كلها في نداء واحد، وعلى جهاز بـ١ جيجا رام السور الطوال بتتقتل (rc=137). استخدم `transcribe_long.py` بدلًا منه، وهو بيقسّم الصوت على قطع في السكوت وبيخزّن كل قطعة:

```bash
python3 transcribe_long.py --surah NNN --audio ../src --text uthmani.json \
        --out ../build/NNN --budget 3000 --no-watermark
# لو خرج بـ75: التفريغ لسه بيتجمع، شغّله تاني. لما يخلص بيشغّل align_surah لوحده.
```

للخطوات اللي بتاخد أكتر من نافذة النداء الواحدة، شغّلها منفصلة وتابع اللوج:

```bash
setsid nohup python3 transcribe_long.py --surah NNN ... > ../build/NNN/align.log 2>&1 < /dev/null &
tail -f ../build/NNN/align.log
```

## البوابات الإلزامية

**١) بوابة المدد (`duration_gate.py`)**: مدة كل ملف mp3 لازم تساوي (نهاية الحد − بدايته) من `report.csv` بفارق ±٥٠ مللي، وأوقات `report.csv` لازم تطابق حدود `manifest.json`. أي ملف برّه ده = السورة ترجع.

**٢) القاعدة الحاكمة: القطع ممنوع يقسم كلمة.** السكوت مفضّل مش شرط. أي حد قطعه أعلى من -30 dB بيتأكد بتفريغ **الملفين الناتجين**: آخر كلمة في ملف N هي آخر كلمة في الآية N، وأول كلمة في N+1 هي أول كلمة في الآية N+1. الحالة الوحيدة اللي مستحيل تعدي هي كلمة مقطوعة أو مكررة.

**٣) الحالات المسموحة** (`PASS` · `PASS_TIGHT` · `MAWSUL` · `PASS_ACOUSTIC` · `PASS_MAWSUL_VERIFIED` · `PASS_MAWSUL_LEAK` · `PASS_MAWSUL_END` · `PASS_MAWSUL_HEAD` · `PASS_MAWSUL_HEAD_JOINED` · `PASS_BORROWED` · `PINNED_LOW_SILENCE` · `PINNED` · `SNAP` · `OK` · `TAIL_CUT`) مشروحة كلها بجدول في `METHOD.md` بشروطها. `SNAP_NONE` و`REVIEW` **ممنوعين** يعدّوا: `SNAP_NONE` بوابة المدد بترفضه، و`REVIEW` يفضل `REVIEW` لحد ما يتحل.

**٤) الحدود المثبتة:** `pinned_boundaries.json` في مجلد السورة، بصيغة `{"<رقم الحد>": {"time": ثانية, "reason": "..."}}`، و`boundary_fix` بيلتزم بيها.

## الرفع

- كل عامل يشتغل على **مجلدات سورته بس** داخل `NNN/`.
- **ممنوع** أي عامل يلمس `README.md` الرئيسي في الجذر أو `build-kit/` بعد النسخة دي.
- `scripts/` في الجذر مجلد تاريخي (README بس): الپایپلاين الوحيد المعتمد هو `build-kit/scripts`.
- قبل أي push: `git pull --rebase origin main`، وبعدها push. مفيش force push.
- الرفع بيتم بعد ما بوابة المدد تعدي بصفر أخطاء، وبعد نسخة 128k (stream copy من الماستر بـ`recut_bitrate.py --copy`).
  شرط كل ملف 128k: يغطي `[start, end]` بتاعه كامل، وبدايته مش متأخرة عن `start` بأكتر من 26 مللي، وميتجاوزش `end` بأكتر من إطار واحد (26 مللي).

## شكل مجلد البناء والمخرجات

```
build/NNN/
  NNN_000.mp3 ... NNN_NNN.mp3   (ما عدا 001: مفيش 000، و009: مفيش 000)
  manifest.json                 بدايات ونهايات الآيات + المدد
  report.csv                    حدود وحالة كل حد + صف TAIL_CUT لنهاية السورة
                                (فعدد الصفوف = عدد الملفات، مش عدد الملفات − ١)
  roundtrip.csv / roundtrip.json نتيجة الـround-trip
  pinned_boundaries.json        (اختياري) حدود مثبتة يدويًا
```

## قاعدة التشغيل: مفيش خطوة طويلة تحجز الجلسة

أي خطوة بتاخد أكتر من دقيقتين (التفريغ، `madd_pass` على سورة كبيرة، `round_trip_check`) **لازم** تشتغل كعملية منفصلة، والجلسة ترجع تسأل عن اللوج وتقفل. الجلسة اللي بتستنى خطوة طويلة بتتقتل عند حد الوقت وبتهدر الوقت كله.

```bash
# شغّل الخطوة (أو الپایپلاين كله) منفصلة عن الجلسة
cd /path/to/repo
setsid nohup bash run_surah.sh NNN 3000 > build/NNN/run.log 2>&1 < /dev/null &

# ارجع في نفس الجلسة تسأل (بدون ما تنتظر)
tail -3 build/NNN/run.log
ls build/NNN/.done_* | wc -l      # ماركرز المراحل اللي خلصت
```

- كل مرحلة بتكتب ماركر `.done_<stage>` لما تنجح، فأي إعادة تشغيل بتكمّل من مكانها.
- `madd_pass` و`transcribe_long` ليهم كاش خاص بيهم (`madd.jsonl` و`_asr_cache/`)، فإعادة التشغيل مبتعيدش الشغل.
- لو اللوج بيقول الخطوة لسه شغالة: **اقفل الجلسة** وارجع في الجلسة اللي بعدها. متسيبش الجلسة مستنية.
- قبل أي حساب، اتأكد إن العملية السابقة خلصت فعلًا: `ps aux | grep -c "[r]un_surah"`.

## تشغيل مسار كامل (للعامل اللي بياخد مجموعة سور)

`run_lane.sh` بياخد قائمة سور ويمشّيها واحدة واحدة للآخر، ويسجّل كل نتيجة في `build/lane-report.txt`:

```bash
setsid nohup bash run_lane.sh "002 003 004" ../build > lane.log 2>&1 < /dev/null &
tail -f ../build/lane-report.txt
```

- بيكتشف السورة الطويلة لوحدها (> ٦٠٠ ث) وبيستخدم `transcribe_long`.
- بيتخطى أي سورة خلصت (`.done_silence` موجود).
- أي سورة تفشل في مرحلة أو في بوابة المدد بتتسجل `FAILED (المرحلة)` والمسار بيكمل للي بعدها.
- مفيش رفع من هنا: الرفع بعد مراجعة `lane-report.txt`.

متغيّرات البيئة: `SRC` · `TEXT` · `BUILD` · `SCRIPTS` · `LONG_SECONDS`.

## الملفات المرجعية

`reference/uthmani.json` — النص العثماني اللي كل السكربتات بتقراه (`--text`). ١١٤ سورة، مفتاح كل سورة رقمها، وكل سورة قائمة آياتها بالترتيب. بصمة الملف:

```
sha256  d4c8052974a8eb42b80d4b9da734d6d7…  (1388209 بايت)
```

استخدم الملف ده زي ما هو مع `--text reference/uthmani.json`، ومتعدّلوش: المحاذاة والبوابات كلها مبنية عليه.
