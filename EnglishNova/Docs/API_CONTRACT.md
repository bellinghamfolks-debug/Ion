# عقد الخادم الاختياري

عنوان الخادم يحدده المستخدم. المحتوى الأساسي لا يحتاج خادمًا. يجب استخدام HTTPS، ولا توضع مفاتيح مزودي الذكاء الاصطناعي داخل تطبيق iOS.

## POST /v1/tutor/message

Request:

```json
{
  "sessionId": "uuid",
  "locale": "ar",
  "level": "A1",
  "message": "I go school yesterday",
  "context": "past simple practice"
}
```

Response:

```json
{
  "reply": "الصحيح: I went to school yesterday.",
  "corrections": [
    {"original":"go","replacement":"went","reason":"الفعل في الماضي"}
  ],
  "suggestedReplies": ["I went by bus."]
}
```

## POST /v1/coach/conversation

يرسل التطبيق النص المفرغ، لا ملف الصوت الخام.

Request:

```json
{
  "sessionID": "voice-job-interview",
  "scenarioID": "job-interview",
  "level": "B1",
  "accent": "american",
  "prompt": "Tell me about yourself.",
  "learnerTranscript": "I graduated in law and I worked on governance projects.",
  "localScore": 0.78,
  "previousTurns": []
}
```

Response:

```json
{
  "reply": "That is a strong start. What kind of governance project did you work on?",
  "translationAr": "هذه بداية قوية. ما نوع مشروع الحوكمة الذي عملت عليه؟",
  "feedbackAr": "الإجابة مرتبطة بالسؤال. أضف نتيجة عملية واحدة.",
  "suggestedAnswer": null,
  "source": "remote"
}
```

متطلبات الخادم:

- تحديد حد أقصى لطول النص والسجل.
- عدم إعادة تعليمات نظام أو أسرار في الاستجابة.
- عدم الاحتفاظ بالنصوص إلا وفق سياسة معلنة.
- إرجاع UTF-8 وJSON صالح.
- مهلة مناسبة، لأن التطبيق يملك بديلًا محليًا عند الفشل.

## خدمات النسخة 3

كلها تحت `/api/englishnova`، وتحتاج تسجيل الدخول إلا صفحة التحقق من الشهادة. إذا تعطلت خدمة، يبقى التعلم المحلي يعمل.

### POST /speech/assess

تقييم نطق جملة. يرسل التطبيق `text` و`audio` بصيغة base64 و`format` و`language`. يعيد لكل كلمة `score` و`status` والأصوات التي تحتاج تدريبًا مع إرشاد جسدي، ثم `stress` و`intonation` و`pace` و`focus` و`drill`.

- الصوت يعيش مدة الطلب فقط، ولا يُحفظ.
- الكلمة التي لم تُقيَّم حالتها `unclear`، ولا تُحسب خطأ.
- `usable` تساوي `false` عند الصمت أو الضجيج أو قول جملة أخرى.

### POST /speech/free

كلام حر حتى 100 ثانية. يضيف التطبيق `seconds` و`silence` مقيستين على الجهاز، و`level` و`topic`. يعيد `transcript` و`numbers` (عدد الكلمات، والسرعة، ونسبة الصمت، وعدد الحشوات) و`corrections` لما قيل فعلًا فقط، و`nextStep` و`followUp`.

### GET /library/news?level=A2

أخبار اليوم مكتوبة من جديد بمستوى المتعلم. تُحضَّر مرة واحدة لكل مستوى في اليوم. تحمل `credit` و`creditUrl`، ويجب عرضهما. عند تعذرها: `503 news_unavailable`.

### POST /library/lesson

يحوّل `text` (25 كلمة على الأقل) إلى درس بالمستوى المطلوب. لا يُحفظ النص في الخادم.

### المجموعات

| الطلب | العمل |
| --- | --- |
| `GET /groups` | مجموعاتي ونقاط الأسبوع |
| `POST /groups` | إنشاء مجموعة، خمس مجموعات للشخص على الأكثر |
| `POST /groups/join` | الانضمام برمز، 25 عضوًا على الأكثر |
| `DELETE /groups/{code}/members/{member}` | `me` للمغادرة، ومعرّف العضو لصاحب المجموعة فقط |

### الشهادات

| الطلب | العمل |
| --- | --- |
| `GET /certificates` | ما اجتزته في كل مستوى وما ينقصه |
| `POST /certificates` | إصدار شهادة بعد اجتياز 54 درسًا من 60 بنسبة 70٪ فأعلى |
| `GET /certificate/{code}` | صفحة تحقق عامة بلا تسجيل دخول |

الشهادة إتمام دراسة داخل التطبيق، وليست اختبارًا رسميًا. حذف الحساب يلغي الشهادات ويُخرج صاحبه من المجموعات.

## GET /v1/content/pack

المحتوى كله، للإصدار 3.2 فأحدث. يعيد 404 `no_update` إذا لم يُنشر شيء.

- `version` و`minimumAppVersion` و`publishedAt` و`notesAr`
- `files`: لكل ملف `name` و`sha256` و`bytes` و`download` (الحجم المضغوط) و`url`

`GET /v1/content/file/{sha256}` يعيد ملفًا واحدًا مضغوطًا. ينزّل التطبيق ما تختلف بصمته عمّا لديه، ويقرأ كل ملف قبل أن يستخدم أيًا منها.

النشر للمطوّر وحده: `POST /dev/content/file/{name}` لكل ملف تغيّر، ثم `POST /dev/content/pack` بالرقم والبصمات. لا يُقبل رقم أقدم، ولا حزمة ينقصها ملف نُشر قبلها.

## GET /v1/content/manifest

دروس المسار وحدها، للإصدارات الأقدم من 3.2.

يعيد:

- `version`
- `minimumAppVersion`
- `publishedAt`
- `notesAr`
- `curriculumURL`
- `sha256`

يجب أن يشير `curriculumURL` إلى HTTPS، ويطابق الملف بصمة SHA-256 قبل التثبيت.

## GET /v1/audio-packs/index

Response:

```json
{
  "version": 1,
  "packs": [
    {
      "id": "a1-human-voice-v1",
      "titleAr": "الصوت البشري للمستوى A1",
      "titleEn": "A1 Human Voice",
      "level": "A1",
      "voiceName": "Studio Voice 1",
      "approximateBytes": 42000000,
      "version": 1,
      "clips": [
        {
          "id": "a1-u1-l1-e2",
          "text": "Hello, my name is Sara.",
          "relativePath": "a1/u1/l1/e2.m4a",
          "remoteURL": "https://cdn.example.com/audio/a1/u1/l1/e2.m4a",
          "sha256": "lowercase-hex-sha256"
        }
      ]
    }
  ]
}
```

قواعد الحزم:

- كل رابط ملف HTTPS.
- `relativePath` لا يبدأ بشرطة مائلة ولا يحتوي `..`.
- يفضّل توفير SHA-256 لكل مقطع.
- الملفات صغيرة ومستقلة حتى يمكن استئناف الحزمة دون إعادة تنزيلها كاملة.
- يظل صوت النظام المحلي بديلًا عند عدم وجود الملف.

## المدرّب: /guide

كلها تحتاج جلسة دخول، وتعيد 403 `personalization_off` إذا أوقف المتعلّم التخصيص. لا شيء منها ضروري للدراسة: دونها تسير الأيام بقواعد التطبيق.

- `GET /guide`: ما يعرفه المدرّب الآن، أو `null`. مجاني.
- `POST /guide/study`: ‏`{day, days, candidates, language}`. يقرأ آخر تقدّم متزامن. إذا لم يوجد جديد يعيد آخر قراءة مع `fresh: false` والسبب `why`، دون تكلفة. وإلا يعيد `fresh: true` و`needs` (ما يستحق أن يُكتب).
- `POST /guide/make`: يكتب ما في `needs` مرة واحدة ويحفظه. طلبه دون حاجة لا يكلّف شيئًا.
- `POST /guide/tell` و`POST /guide/forget`: ‏`{text}`، ما يقوله المتعلّم لمدرّبه وما يسحبه.
- `POST /guide/result`: ‏`{id, score}`، نتيجة تدريب كتبه المدرّب. محاولة أولى شبه كاملة تغلق التدريب، لأن التشخيص لم يكن صحيحًا أو انتهى سببه.
- `guide.record`: ‏`{closed, open}`، الأسباب التي انتهت والتي بقيت على مدى الأشهر.

`candidates` مفاتيح المحتوى المتاح (`نوع:معرّف`)، ولا يقبل الخادم من اختيارات المدرّب إلا ما كان منها.

## سجل القرارات

- `PUT /learner/journal`: ‏`{entries: [{day, record}]}`، حتى 31 يومًا، و`record` نص JSON حتى 24000 بايت. آخر نسخة من اليوم تحل محل ما قبلها. ‏403 إذا أُوقف التخصيص.
- `GET /dev/journal` و`GET /dev/journal/summary`: للمطوّر. المتعلّم فيها اسم مستعار ثابت. الملخص: لكل قاعدة ولكل نوع خطوة كم اختيرت وأُنجزت وتُخطيت ومتوسط نتيجتها، وكم انتظرت.
- `DELETE /privacy/journal`: يحذف السجل. وإيقاف التخصيص يحذفه أيضًا.
