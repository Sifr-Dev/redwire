# Benchmarks

**English** | [العربية](ar/benchmarks.md)

Loopback with one RESP client and 500 sequential operations per phase against a
snapshot on the root filesystem.

- **Machine:** AMD Ryzen 7 7435HS, 8 cores and 16 threads, 15 GiB RAM, Linux
  7.3.6-zen1-1-zen. Go 1.27.4, local `go build`.
- **Workload:** `SET k{i} v{i}` and then `GET k{i}` for i from 0 to 499, with
  default limits and one snapshot file.
- **Method:** wall clock around 500 round trips from a Python socket client, one
  round trip at a time. Operations per second is 500 divided by elapsed time.
- **Snapshot location:** the root filesystem, not a memory-backed temporary
  filesystem. A tmpfs run does not measure the `fsync` cost that the durability
  model pays.

Three fresh runs against separate snapshot files:

| Run | `SET` total | `SET` ops/s | `GET` total | `GET` ops/s |
|---|---|---|---|---|
| 1 | 1.438 s | 348 | 0.051 s | 9,731 |
| 2 | 1.435 s | 348 | 0.072 s | 6,909 |
| 3 | 1.496 s | 334 | 0.050 s | 9,925 |

Median: `SET` 1.438 s at about 348 operations per second, `GET` 0.051 s at
about 9,700 operations per second. The snapshot file after the run was 18,248
bytes.

The `SET` figure is dominated by the file `fsync` and the full-snapshot rewrite,
which is the design. The `GET` figure is client-bound because the benchmark
waits for each reply, so it is not a server throughput ceiling.

To repeat the measurement, run the server in one shell:

```sh
go build -o redwire ./cmd/redwire
./redwire server -addr 127.0.0.1:6393 -snapshot ./bench.json &
```

Then run the client in the same directory:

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

A single run of that script produced:

```text
SET  n=500  total 1.486 s  ops/s 336
GET  n=500  total 0.066 s  ops/s 7566
```
