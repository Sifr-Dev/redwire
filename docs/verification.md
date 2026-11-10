# Verification

**English** | [العربية](ar/verification.md)

## Gates

These commands are the release gate. The outputs below are from a run with Go
1.27.4 on Linux amd64.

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

CI runs the same gates with a 5-second fuzz budget.

## Test inventory

The module has 17 top-level Go tests and one fuzz target:

| Package | Tests | What they cover |
|---|---|---|
| `internal/resp` | 5 plus `FuzzReadCommand` | Arrays of bulk strings, rejected inline and malformed input, element and byte bounds, header length, fragmented input, reply encoders |
| `internal/server` | 4 | TTL and persistence over TCP, connection admission, protocol bound, graceful shutdown, full command round trip |
| `internal/store` | 8 | Get/Set/Delete/Exists, concurrent access, hard limits and replacement accounting, absolute TTL, snapshot recovery, corruption and truncation rejection, injected file and directory `fsync` failures |

The store test `TestSnapshotRejectsCorruptionAndTruncation` also runs three
subtests: truncated file, checksum mutation, and trailing JSON.

## Fuzz target

`FuzzReadCommand` feeds arbitrary bytes to `resp.ReadCommand` through a
64-byte reader. The property is safety, not semantic validity: a malformed
command may return any error, but the parser must not panic, must not loop
without consuming input, and must not return a command above the array-element
or bulk-length bounds. The 10-second run above completed 4,398,678 executions
with no failure. The first run added three interesting corpus inputs; the repeat
run started from the 32-entry corpus and added none. No run found a panic or a
bound violation.

## Recoverable writes

A key set before a clean stop was present after a restart against the same
snapshot. The transcript is from a local run:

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

The failure tests use package-level hooks to inject an error in the file
`fsync` or the directory `fsync`. They verify that a failed mutation does not
change the in-memory store or the old snapshot. They are not power-loss tests
and they do not claim to simulate a disk that acknowledges writes out of order.

## Raw protocol

The server speaks RESP2 arrays of bulk strings. This exchange was sent to a
local instance:

```text
>>> b'*1\r\n$4\r\nPING\r\n'
<<< b'+PONG\r\n'
>>> b'*3\r\n$3\r\nSET\r\n$3\r\nraw\r\n$4\r\nline\r\n'
<<< b'+OK\r\n'
>>> b'*2\r\n$3\r\nGET\r\n$3\r\nraw\r\n'
<<< b'$4\r\nline\r\n'
```
