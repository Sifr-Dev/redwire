<div dir="rtl" align="right">

[English](../verification.md) | **العربية**

# التحقق

## البوابات

هذه الأوامر هي بوابة الإصدار. والناتج أدناه من تشغيل بـ Go 1.27.4 على Linux
amd64.

```console
$ gofmt -l cmd internal
$ go vet ./...
$ go test -race -count=1 ./...
ok  	github.com/Sifr-Dev/redwire/internal/resp	1.122s
ok  	github.com/Sifr-Dev/redwire/internal/server	1.037s
ok  	github.com/Sifr-Dev/redwire/internal/store	1.193s
$ go build ./...
$ go test ./internal/resp -run '^$' -fuzz '^FuzzReadCommand$' -fuzztime=10s
fuzz: elapsed: 0s, gathering baseline coverage: 32/32 completed, now fuzzing with 16 workers
fuzz: elapsed: 3s, execs: 1264825 (421534/sec), new interesting: 0 (total: 32)
fuzz: elapsed: 6s, execs: 2578860 (438051/sec), new interesting: 0 (total: 32)
fuzz: elapsed: 9s, execs: 3936665 (452503/sec), new interesting: 0 (total: 32)
fuzz: elapsed: 10s, execs: 4398678 (419502/sec), new interesting: 0 (total: 32)
PASS
ok  	github.com/Sifr-Dev/redwire/internal/resp	10.116s
```

يشغّل CI البوابات نفسها بميزانية تشويش 5 ثوانٍ.

## جرد الاختبارات

للوحدة 17 اختبارًا علويًا في Go وهدف تشويش واحد:

| الحزمة | الاختبارات | ما تغطيه |
|---|---|---|
| `internal/resp` | 5 إضافة إلى `FuzzReadCommand` | مصفوفات سلاسل bulk، ورفض الإدخال المباشر والمشوّه، وحدود العناصر والبايتات، وطول الترويسة، والإدخال المجزأ، ومرمّزات الرد |
| `internal/server` | 4 | TTL والحفظ عبر TCP، وقبول الاتصالات، وحدّ البروتوكول، والإيقاف السلس، ورحلة أمر كاملة |
| `internal/store` | 8 | Get/Set/Delete/Exists، والوصول المتزامن، والحدود الصارمة ومحاسبة الاستبدال، و TTL المطلق، واسترداد اللقطة، ورفض التلف والاقتطاع، وفشل `fsync` المحقون للملف والمجلد |

يشغّل اختبار المخزن `TestSnapshotRejectsCorruptionAndTruncation` ثلاثة اختبارات
فرعية أيضًا: ملف مقتطع، وتغيير في الخلاصة، و JSON زائد في النهاية.

## هدف التشويش

يغذّي `FuzzReadCommand` بايتات اعتباطية إلى `resp.ReadCommand` عبر قارئ بحجم
64 بايتًا. والخاصية هي السلامة، لا الصحة الدلالية: يجوز للأمر المشوّه أن يرجع
أي خطأ، لكن المحلل يجب ألا ينهار، وألا يدور بلا استهلاك إدخال، وألا يرجع أمرًا
يتجاوز حدود عناصر المصفوفة أو طول bulk. والتشغيل البالغ 10 ثوانٍ أعلاه أكمل
4,398,678 تنفيذًا بلا فشل. أضاف التشغيل الأول ثلاثة مدخلات مثيرة للاهتمام إلى
المجموعة؛ وبدأ التشغيل المكرر من مجموعة من 32 مدخلًا ولم يضف شيئًا. ولم يجد أي
تشغيل انهيارًا أو خرق حدّ.

## الكتابات القابلة للاسترداد

كان مفتاح مضبوط قبل إيقاف نظيف موجودًا بعد إعادة التشغيل على اللقطة نفسها. والنص
من تشغيل محلي:

```console
$ redis-cli --no-raw -p 6391 SET durable value
OK
$ kill -TERM 1565695
$ cat server.log
redwire: listening on 127.0.0.1:6391 (snapshot="./redwire.json")
server: received terminated; shutting down
server: shutdown complete
$ redwire server -addr 127.0.0.1:6391 -snapshot ./redwire.json
redwire: listening on 127.0.0.1:6391 (snapshot="./redwire.json")
$ redis-cli --no-raw -p 6391 GET durable
"value"
$ redis-cli --no-raw -p 6391 PTTL durable
(integer) -1
```

تستخدم اختبارات الفشل خطافات على مستوى الحزمة لحقن خطأ في `fsync` للملف أو
`fsync` للمجلد. وهي تتحقق من أن تعديلًا فاشلًا لا يغيّر المخزن في الذاكرة ولا
اللقطة القديمة. وهي ليست اختبارات انقطاع طاقة، ولا تدّعي محاكاة قرص يقرّ
بالكتابات بترتيب مختلف.

## البروتوكول الخام

يتحدث الخادم مصفوفات RESP2 من سلاسل bulk. وهذا التبادل أُرسل إلى نسخة محلية:

```text
>>> b'*1\r\n$4\r\nPING\r\n'
<<< b'+PONG\r\n'
>>> b'*3\r\n$3\r\nSET\r\n$3\r\nraw\r\n$4\r\nline\r\n'
<<< b'+OK\r\n'
>>> b'*2\r\n$3\r\nGET\r\n$3\r\nraw\r\n'
<<< b'$4\r\nline\r\n'
```

</div>
