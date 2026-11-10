<div dir="rtl" align="right">

[English](../benchmarks.md) | **العربية**

# قياسات الأداء

عبر loopback بعميل RESP واحد و500 عملية متتالية لكل طور على لقطة في نظام الملفات
الجذري.

- **الجهاز:** AMD Ryzen 7 7435HS، 8 أنوية و16 خيطًا، 15 GiB من الذاكرة، Linux
  7.3.6-zen1-1-zen. وGo 1.27.4، بناء محلي بـ `go build`.
- **الحمل:** `SET k{i} v{i}` ثم `GET k{i}` حيث i من 0 إلى 499، بالحدود
  الافتراضية وملف لقطة واحد.
- **الطريقة:** ساعة حائط حول 500 رحلة ذهاب وإياب من عميل مقبس في Python، رحلة
  واحدة في المرة. والعمليات في الثانية هي 500 مقسومة على الزمن المنقضي.
- **موضع اللقطة:** نظام الملفات الجذري، لا نظام ملفات مؤقت مدعوم بالذاكرة.
  فتشغيل على tmpfs لا يقيس كلفة `fsync` التي يدفعها نموذج الدوام.

ثلاثة تشغيلات جديدة على ملفات لقطة منفصلة:

| التشغيل | إجمالي `SET` | `SET` عملية/ث | إجمالي `GET` | `GET` عملية/ث |
|---|---|---|---|---|
| 1 | 1.438 s | 348 | 0.051 s | 9,731 |
| 2 | 1.435 s | 348 | 0.072 s | 6,909 |
| 3 | 1.496 s | 334 | 0.050 s | 9,925 |

الوسيط: `SET` عند 1.438 s بنحو 348 عملية في الثانية، و`GET` عند 0.051 s بنحو
9,700 عملية في الثانية. وكان ملف اللقطة بعد التشغيل 18,248 بايتًا.

رقم `SET` يغلب عليه `fsync` للملف وإعادة كتابة اللقطة كاملة، وهذا هو التصميم.
ورقم `GET` محدود بالعميل لأن قياس الأداء ينتظر كل رد، فهو ليس سقف إنتاجية
للخادم.

لإعادة القياس، شغّل الخادم في طرفية:

```sh
go build -o redwire ./cmd/redwire
./redwire server -addr 127.0.0.1:6393 -snapshot ./bench.json &
```

ثم شغّل العميل في المجلد نفسه:

```sh
python3 - <<'PY'
import socket, time

def enc(*args):
    out = f"*{len(args)}\r\n".encode()
    for a in args:
        b = a.encode()
        out += f"${len(b)}\r\n".encode() + b + b"\r\n"
    return out

def read_reply(f):
    line = f.readline()
    if line.startswith(b"$"):
        n = int(line[1:].strip())
        if n < 0:
            return b"(nil)"
        return f.read(n + 2)[:-2]
    return line.strip()

s = socket.create_connection(("127.0.0.1", 6393))
f = s.makefile("rb")
t0 = time.perf_counter()
for i in range(500):
    s.sendall(enc("SET", f"k{i}", f"v{i}"))
    assert read_reply(f) == b"+OK"
t1 = time.perf_counter()
for i in range(500):
    s.sendall(enc("GET", f"k{i}"))
    assert read_reply(f) == f"v{i}".encode()
t2 = time.perf_counter()
print(f"SET  n=500  total {t1-t0:.3f} s  ops/s {500/(t1-t0):.0f}")
print(f"GET  n=500  total {t2-t1:.3f} s  ops/s {500/(t2-t1):.0f}")
s.close()
PY
```

أنتج تشغيل واحد لذلك السكربت:

```text
SET  n=500  total 1.486 s  ops/s 336
GET  n=500  total 0.066 s  ops/s 7566
```

</div>
