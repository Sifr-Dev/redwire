<div align="center">

# redwire

<p align="center"><img src="assets/brand/product.svg" alt="redwire" width="64" height="64"></p>

**A small, bounded RESP2 key-value server with synchronous atomic snapshots.**

<p>
  <img alt="Go 1.26.3" src="https://img.shields.io/badge/GO-1.26.3-00ADD8?style=for-the-badge&logo=go&logoColor=white&labelColor=05070a">
  <img alt="Build: go build" src="https://img.shields.io/badge/BUILD-GO_BUILD-c8cdd7?style=for-the-badge&labelColor=05070a">
  <img alt="Tests: 17 passing + fuzz" src="https://img.shields.io/badge/TESTS-17_PASSING_%2B_FUZZ-39c5cf?style=for-the-badge&labelColor=05070a">
  <img alt="License MIT" src="https://img.shields.io/badge/LICENSE-MIT-2ea043?style=for-the-badge&labelColor=05070a">
  <img alt="CI" src="https://github.com/Sifr-Dev/redwire/actions/workflows/ci.yml/badge.svg">
</p>

</div>

redwire is a bounded RESP2 key-value server written in Go. It stores strings
and writes a full, checksummed snapshot to disk before it acknowledges a
mutation. It is not Redis: it implements nine commands, rejects inline commands,
and enforces hard limits on keys, memory, connections, and request size.

Use it as a small local store or as a reference for synchronous atomic snapshot
writes. Do not expose it to a network: there is no authentication, no TLS, and
no ACL.

<p align="center"><a href="README.ar.md">العربية</a> · <strong>English</strong></p>

## Install

```sh
go install github.com/Sifr-Dev/redwire/cmd/redwire@latest
```

The main package lives in `cmd/redwire`, so the install path includes it. The
command installs the `redwire` binary into `$(go env GOBIN)` when that variable
is set, otherwise into `$(go env GOPATH)/bin`. It requires Go 1.26.3 or newer.
The module path is `github.com/Sifr-Dev/redwire`, the command package is
`cmd/redwire`, and the installed binary is `redwire`.

## Quick start

Start the server on loopback with a snapshot file in one terminal:

```console
$ redwire server -addr 127.0.0.1:6391 -snapshot ./redwire.json
redwire: listening on 127.0.0.1:6391 (snapshot="./redwire.json")
```

Then use `redis-cli` in another terminal. This is a real transcript from a
local run:

```console
$ redis-cli --no-raw -p 6391 PING
PONG
$ redis-cli --no-raw -p 6391 SET greeting hello
OK
$ redis-cli --no-raw -p 6391 GET greeting
"hello"
$ redis-cli --no-raw -p 6391 EXISTS greeting
(integer) 1
$ redis-cli --no-raw -p 6391 PEXPIRE greeting 60000
(integer) 1
$ redis-cli --no-raw -p 6391 TTL greeting
(integer) 60
$ redis-cli --no-raw -p 6391 PTTL greeting
(integer) 59990
$ redis-cli --no-raw -p 6391 DEL greeting
(integer) 1
$ redis-cli --no-raw -p 6391 GET greeting
(nil)
$ redis-cli --no-raw -p 6391 TTL greeting
(integer) -2
```

An empty `-snapshot` turns saving off. The default address is
`127.0.0.1:6379`.

## Commands

| Command | Reply | Notes |
|---|---|---|
| `PING [message]` | `+PONG` or the message as a bulk string | |
| `SET key value` | `+OK` | Clears any previous TTL |
| `GET key` | bulk string or nil | |
| `DEL key` | `:1` or `:0` | |
| `EXISTS key` | `:1` or `:0` | |
| `PEXPIRE key ms` | `:1` or `:0` | Zero or a negative value deletes the key |
| `TTL key` | `:seconds`, `:-1`, or `:-2` | Rounds up; `-1` no expiry, `-2` absent |
| `PTTL key` | `:milliseconds`, `:-1`, or `:-2` | Rounds down |
| `QUIT` | `+OK`, then closes | |

Requests must be arrays of bulk strings. Inline commands are rejected, and a
wrong argument count returns an error.

## Deliberately not implemented

- Data types other than strings: lists, sets, hashes, sorted sets, streams,
  bitmaps, HyperLogLog, and geospatial indexes.
- `SET` options (`EX`, `PX`, `NX`, `XX`, `KEEPTTL`, `GET`) and multi-key or
  numeric commands (`MSET`, `MGET`, `APPEND`, `INCR`, `DECR`, `TYPE`, `KEYS`,
  `SCAN`, `RENAME`, `FLUSHDB`).
- Transactions (`MULTI`/`EXEC`), pub/sub, scripting (`EVAL`), cluster,
  replication, and RESP3.
- Authentication, TLS, ACLs, protected mode, `CONFIG`, `INFO`, `MONITOR`, and a
  `SHUTDOWN` command. The process exits on SIGINT or SIGTERM.
- Multiple databases. There is one keyspace.
- RDB or AOF persistence. The only persistence format is the redwire JSON
  snapshot.

## Options and limits

| Option | Default | Meaning |
|---|---|---|
| `-addr` | `127.0.0.1:6379` | Listen address |
| `-snapshot` | none | Snapshot file; empty means memory only |
| `-max-keys` | 10,000 | Most live keys |
| `-max-memory-bytes` | 64 MiB | Most live key and value bytes |
| `-max-connections` | 128 | Most clients |

A single command is limited to 1,024 elements, 1 MiB per bulk string, 2 MiB in
total, and 512 bytes per header line. A connection is closed after 30 seconds
idle or mid-command, and a reply must be written within 10 seconds. SIGINT and
SIGTERM shut the server down cleanly.

The memory limit counts live key and value bytes only. It does not include Go
heap overhead, map overhead, the candidate copy, JSON and base64 buffers, or the
operating system page cache, so a snapshot write can use more process memory
than `-max-memory-bytes`. The limits are hard: a mutation that would exceed the
key or byte bound is rejected and both memory and the snapshot stay unchanged.

## Durability guarantee

A successful write is on disk before the reply leaves the server. Each mutation
runs the same sequence under one lock:

1. Apply the mutation to a candidate copy of the map and enforce the key and
   byte limits.
2. Encode the candidate as the versioned JSON snapshot with a CRC-32.
3. Write it to a unique temporary file in the snapshot directory, `fsync` the
   file, and close it.
4. `rename` the temporary file over the configured snapshot path.
5. `fsync` the parent directory, publish the candidate in memory, and reply.

The rename is atomic. A crash before step 4 leaves the previous snapshot
intact. A crash after step 4 leaves either the old snapshot or the new snapshot,
never a mixture. At startup the decoder refuses a truncated, corrupt,
duplicate-key, or wrong-version file, so the server never starts from a partial
snapshot.

The guarantee has one limit. If step 5 fails after the rename because the
directory `fsync` returns an error, the command returns an error and the
in-memory state is not published, but the new snapshot may already be on disk
and can survive a crash. The new file is whole and checksummed. No path
publishes a torn snapshot.

Writes are serialized. While one mutation is writing its snapshot, a second
write blocks on the store lock and runs after the first commit finishes. It
sees the first write in the candidate it snapshots. Reads take the same lock, so
a client never observes a half-applied mutation. The cost is that every write
copies and rewrites the full dataset, so write latency grows with the number of
live keys and bytes.

## Performance

On the machine in [docs/benchmarks.md](docs/benchmarks.md), the median of three
runs of 500 sequential `SET`s against a snapshot on the root filesystem was
1.438 s (about 348 operations per second). The median `GET` run was 0.051 s
(about 9,700 operations per second). The `SET` figure is dominated by the
`fsync` and the full-snapshot rewrite, which is the design. The `GET` figure is
client-bound because the benchmark waits for each reply.

## Testing

```sh
gofmt -l cmd internal
go vet ./...
go test -race -count=1 ./...
go build ./...
go test ./internal/resp -run '^$' -fuzz '^FuzzReadCommand$' -fuzztime=10s
```

The module has 17 top-level Go tests and one fuzz target: 5 tests in
`internal/resp`, 4 in `internal/server`, and 8 in `internal/store`. The fuzz
target feeds arbitrary bytes to the RESP2 reader and fails on a panic, an
accepted command above 1,024 elements, or an accepted bulk above 1 MiB. A
10-second run completed 4,398,678 executions with no failure; the target added
three interesting corpus inputs on its first run and none on the repeat run that
started from the 32-entry corpus. CI runs formatting, vet, the race tests, the
build, and a 5-second fuzz run. Test details are in
[docs/verification.md](docs/verification.md) and the package layout is in
[docs/architecture.md](docs/architecture.md).

The deep documents are in [`docs/`](docs/), with Arabic editions in
[`docs/ar/`](docs/ar/).

<p align="center"><picture><source media="(prefers-color-scheme: light)" srcset="assets/brand/lockup-horizontal-light.svg"><img src="assets/brand/lockup-horizontal-dark.svg" alt="Sifr" width="240"></picture><br><sub><a href="https://sifr.is-a.dev/p/redwire/">redwire</a> · part of <a href="https://sifr.is-a.dev">Sifr</a> · <a href="assets/brand/README.md">Brand assets</a></sub></p>

## License

MIT, Copyright (c) 2026 Mohamed Salahy. See [LICENSE](LICENSE).
