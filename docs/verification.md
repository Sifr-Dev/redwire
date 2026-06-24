# Verification

## Gates

```console
$ gofmt -l cmd internal
$ go vet ./...
$ go test -race -count=1 ./...
ok  	github.com/Sifr-Dev/redwire/internal/resp	1.113s
ok  	github.com/Sifr-Dev/redwire/internal/server	1.022s
ok  	github.com/Sifr-Dev/redwire/internal/store	1.177s
$ go build ./...
$ go test ./internal/resp -run '^$' -fuzz '^FuzzReadCommand$' -fuzztime=5s
```

CI runs the same commands, with a 5-second fuzz run.

## How the tests are counted

Go counts a test function once. `internal/resp` has 5 tests plus
`FuzzReadCommand`, `internal/server` has 4, and `internal/store` has 8, so the
module has 17 tests and one fuzz target. `go test -v` prints more outcomes
because the fuzz target runs its 5 seed corpus entries and three corruption
cases run as subtests.

The `packaging/arch/src/` tree holds a release snapshot of the same test files
and is not part of the module, so it is not counted.

## What is covered

- `internal/resp`: arrays of bulk strings, inline commands rejected, element and
  byte limits, header-line length, and the fuzz target over arbitrary input.
- `internal/store`: TTL arithmetic with `TTL` rounded up and `PTTL` rounded down,
  `-1` and `-2` replies, non-positive `PEXPIRE` deleting the key, the versioned
  JSON snapshot with base64 keys and values plus CRC-32, rejection of duplicate
  keys, oversize data, truncation and corruption at startup, and injected
  `fsync`, rename and directory-`fsync` failures.
- `internal/server`: admission, per-connection deadlines, dispatch and graceful
  shutdown over real loopback TCP.

## Recovery

After 500 synchronous `SET`s and a clean stop, a restart against the same
snapshot returned `k0 = v0` and `k499 = v499`:

```console
$ ./redwire cli -addr 127.0.0.1:6382 GET k0
"v0"
$ ./redwire cli -addr 127.0.0.1:6382 GET k499
"v499"
```

## CLI replies

```console
$ ./redwire cli SET greeting hello
+OK
$ ./redwire cli PEXPIRE greeting 60000
(integer) 1
$ ./redwire cli TTL greeting
(integer) 60
$ ./redwire cli GET greeting
"hello"
$ ./redwire cli DEL greeting
(integer) 1
$ ./redwire cli GET greeting
(nil)
$ ./redwire cli TTL greeting
(integer) -2
```
