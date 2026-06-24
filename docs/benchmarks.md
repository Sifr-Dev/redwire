# Benchmarks

Loopback with one RESP client and 500 sequential operations against a snapshot on
this machine's filesystem.

- **Machine:** AMD Ryzen 7 7435HS (8 cores, 16 threads), 15 GiB RAM, Linux
  7.3.6-zen1-1-zen. Go 1.27.4, `go build`.
- **Workload:** `SET k{i} v{i}` and then `GET k{i}` for i from 0 to 499, snapshot
  in `/tmp`, default limits.
- **Method:** wall clock around 500 round trips from a Python socket client, one
  round trip at a time, operations per second = 500 / elapsed.

```text
SET  n=500  total 0.205 s  ops/s 2436
GET  n=500  total 0.045 s  ops/s 11020
snapshot size after the run: 18,248 bytes
```

The `SET` figure is dominated by the `fsync` plus full-snapshot protocol, which
is the design and not an accident. The `GET` figure is partly client bound
because Python waits for each reply, so it is not a server throughput ceiling.

To repeat it:

```sh
go build -o redwire ./cmd/redwire
./redwire server -addr 127.0.0.1:6382 -snapshot ./bench.json &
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

s = socket.create_connection(("127.0.0.1", 6382))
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
ls -l bench.json
```
