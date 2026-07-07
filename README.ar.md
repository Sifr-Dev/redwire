<div align="center">

<img src="assets/banner.svg" alt="redwire: خادم مفتاح/قيمة RESP2 محدود" width="100%">

# redwire

**خادم مفتاح/قيمة RESP2 صغير ومحدود الموارد، مع لقطات ذرّية متزامنة للاستمرارية.**

</div>

<p align="center">
  <strong>العربية</strong> · <a href="README.md">English</a>
</p>

<div dir="rtl" align="right">

خادم مفاتيح وقيم صغير يتحدث بروتوكول Redis (RESP2) ويحفظ كل تغيير على القرص قبل
أن يردّ. هو ليس Redis. يدعم عشرة أوامر وله حدود صارمة.

استخدمه لتتعلم كيف تعمل الكتابة الدائمة، أو كمخزن محلي صغير. ولا تعرّضه على شبكة:
لا توجد مصادقة ولا TLS.

## التثبيت

```sh
git clone https://github.com/Sifr-Dev/redwire.git
cd redwire
go build -o redwire ./cmd/redwire
```

اسم الوحدة والملف التنفيذي والحزمة `redwire`. ووصفة Arch في `packaging/arch/`،
وخطوات الإصدار في [docs/RELEASE.md](docs/RELEASE.md).

## البدء السريع

شغّل الخادم على loopback مع ملف لقطة:

```sh
./redwire server -addr 127.0.0.1:6379 -snapshot ./redwire.json
```

```console
$ ./redwire cli SET greeting hello
+OK
$ ./redwire cli PEXPIRE greeting 60000
(integer) 1
$ ./redwire cli TTL greeting
(integer) 60
$ ./redwire cli GET greeting
"hello"
$ ./redwire cli EXISTS greeting
(integer) 1
$ ./redwire cli DEL greeting
(integer) 1
$ ./redwire cli GET greeting
(nil)
$ ./redwire cli TTL greeting
(integer) -2
```

ترك `-snapshot` فارغًا يوقف الحفظ، والعنوان الافتراضي على loopback.

## الأوامر

| الأمر | ملاحظات |
|---|---|
| `PING` و`QUIT` | |
| `SET` و`GET` و`DEL` و`EXISTS` | |
| `PEXPIRE key ms` | القيمة صفر أو السالبة تحذف المفتاح |
| `TTL` و`PTTL` | `-1` بلا انتهاء، و`-2` المفتاح غير موجود. `TTL` يقرّب للأعلى و`PTTL` للأسفل |

يجب أن تكون الطلبات مصفوفات من سلاسل bulk. الأوامر المباشرة (inline) مرفوضة، وما
سوى ذلك غير مدعوم.

## الخيارات والحدود

| الخيار | الافتراضي | المعنى |
|---|---|---|
| `-addr` | loopback | عنوان الاستماع |
| `-snapshot` | لا شيء | ملف الحفظ، والفارغ يعني الذاكرة فقط |
| `-max-keys` | 10,000 | أقصى عدد مفاتيح |
| `-max-memory-bytes` | 64 ميبيبايت | أقصى حجم حي للمفاتيح والقيم |
| `-max-connections` | 128 | أقصى عدد عملاء |

لكل أمر: 1,024 عنصرًا كحد أقصى، وميبيبايت واحد للقيمة، و2 ميبيبايت للمجموع.
ويُغلق الاتصال بعد 30 ثانية من الخمول أو أثناء أمر ناقص، ويجب كتابة الرد خلال
10 ثوانٍ. ويتوقف الخادم بسلاسة عند SIGINT وSIGTERM.

## كيف يعمل الحفظ

عند كل تغيير يكتب لقطة كاملة في ملف مؤقت، ثم يزامنه، ثم يعيد تسميته فوق القديم،
ثم يزامن المجلد، وبعدها فقط يردّ. وإن فشلت خطوة تبقى الذاكرة واللقطة القديمة كما
هما. وعند البدء يتوقف الخادم إن وجد لقطة تالفة أو مقطوعة بدل تحميل بيانات ناقصة.
واللقطة بصيغة JSON مُرقَّمة الإصدار مع CRC-32.

الحالة الملتبسة هي فشل مزامنة المجلد بعد إعادة التسمية: يعيد الأمر خطأً ولا
يُنشر التغيير في الذاكرة، لكن اللقطة المعاد تسميتها قد تبقى بعد انقطاع. وهي في كل
الأحوال كاملة ومفحوصة.

## الحدود

- كل تغيير يعيد كتابة اللقطة كاملة، فتبطؤ الكتابة كلما كبرت البيانات.
- لا سجل إلحاقي ولا ضغط ولا حفظ في الخلفية ولا معاملات ولا نشر/اشتراك ولا سكربتات
  ولا عنقود ولا نسخ متماثل ولا RESP3.
- لا AUTH ولا TLS ولا ACL، ولا استخدام آمن للقطة واحدة من عمليتين.
- حدود الذاكرة تحسب بايتات المفاتيح والقيم الحية فقط وليس ذاكرة العملية كلها.
- تُحذف المفاتيح المنتهية بتأجيل، وقد تبقى في الملف حتى الكتابة التالية.
- اختبارات الأعطال تحاكي الأخطاء، وليست اختبارات انقطاع كهرباء.
- لقطة حزمة Arch في `packaging/arch/` من الإصدار 0.1.1 ولا يعيد CI توليدها.

## ما لا يفعله

- لا سجل إلحاقي ولا نقطة حفظ في الخلفية.
- لا RESP3 ولا دفعات pipelined.
- لا AUTH ولا TLS ولا ACL، ولا قفل ملف لعامل كتابة ثانٍ.
- لا معاملات ولا نشر/اشتراك ولا سكربتات ولا عنقود ولا نسخ متماثل.
- لا اختبار حمل متزامن ولا مسح لأحجام البيانات.

## الأداء

500 عملية `SET` متتالية استغرقت 0.205 ثانية (نحو 2,400 عملية في الثانية)، و500
عملية `GET` استغرقت 0.045 ثانية (نحو 11,000 في الثانية) عبر loopback مع اللقطة
على نظام الملفات في عتاد القياس. رقم `SET` يحكمه `fsync` وكتابة اللقطة الكاملة،
وهذا هو التصميم. العتاد والطريقة في [docs/benchmarks.md](docs/benchmarks.md).

## الاختبار

```sh
gofmt -l cmd internal
go vet ./...
go test -race -count=1 ./...
go build ./...
go test ./internal/resp -run '^$' -fuzz '^FuzzReadCommand$' -fuzztime=5s
```

```console
$ go test -race -count=1 ./...
ok  	github.com/Sifr-Dev/redwire/internal/resp	1.113s
ok  	github.com/Sifr-Dev/redwire/internal/server	1.022s
ok  	github.com/Sifr-Dev/redwire/internal/store	1.177s
```

تضم المجموعة 17 اختبار Go وهدف تلغيم واحدًا، تغطّي قارئ البروتوكول وقواعد انتهاء
الصلاحية وصيغة اللقطة وأعطال `fsync` وإعادة التسمية المُحقونة وسلوك TCP عبر
loopback والإيقاف.
ويشغّل CI التنسيق وvet واختبارات السباق والبناء وجولة تلغيم قصيرة. تفاصيل
الاختبارات في [docs/verification.md](docs/verification.md)، وبنية الحزم في
[docs/architecture.md](docs/architecture.md).

## الترخيص

MIT، انظر [LICENSE](LICENSE).

---

<p align="center">
  <img src="assets/negative-mark.svg" alt="علامة Negative" width="40" height="40"><br>
  <a href="README.md">English</a>
</p>

</div>
