# Architecture

**English** | [العربية](ar/architecture.md)

redwire is one process with one keyspace and one snapshot file. The binary has a
`server` subcommand that listens on TCP and a `cli` subcommand that sends the
same RESP2 commands over a socket. The packages are deliberately small:

| Path | Responsibility |
|---|---|
| `internal/resp` | Bounded RESP2 reader and writer, protocol tests, fuzz target |
| `internal/store` | String store, TTL rules, limits, snapshot encoding and decoding, fault injection hooks |
| `internal/server` | TCP admission, deadlines, dispatch, graceful shutdown |
| `cmd/redwire` | `server` and `cli` entry points |

## RESP2 parser

`internal/resp` accepts one shape: an array of bulk strings. Inline commands,
simple strings, integers, and nested arrays are rejected. The reader enforces
all bounds while it reads, not after it has allocated:

- at most 1,024 array elements;
- at most 1 MiB per bulk string;
- at most 2 MiB for one complete command, including headers and CRLF bytes;
- at most 512 bytes per header line, read through a fixed-size buffer so an
  unterminated line cannot grow without limit;
- non-negative decimal lengths only.

`ReadCommand` returns a `Command` whose `Parts` are the array elements. The
first part is the command verb, upper-cased by `Name`. The server never parses a
command from a string it has already buffered beyond these limits.

The writer has one function per RESP2 reply type used by the server:
`WriteSimpleString`, `WriteError`, `WriteBulk`, and `WriteInt`. A nil bulk is
written as `$-1`.

## Store

`internal/store` owns a `map[string]entry`, where `entry` holds a string value
and an absolute expiry in Unix milliseconds. A zero expiry means the key does
not expire. All operations take the store mutex, so a store is safe for
concurrent connections and no operation observes a partially applied mutation.

Limits are checked before a mutation is committed:

- `MaxKeys` bounds the number of live keys.
- `MaxMemoryBytes` bounds the sum of live key and value bytes. It does not
  include Go heap overhead, map overhead, the candidate copy, or encoding
  buffers.

A write builds a candidate map, checks the limits against the candidate, and
only publishes the candidate after the snapshot commit succeeds. A replacement
is accounted by subtracting the old key and value bytes and adding the new
ones. A delete subtracts the removed key and value.

Expiry is absolute and lazy. Every store operation first removes expired keys
from memory. `TTL` returns the remaining duration and rounds up in the server
response; `PTTL` rounds down. A non-positive `PEXPIRE` deletes the key and is
itself a durable mutation. Expired keys may remain in the snapshot file until
the next effective mutation, but the loader skips them and they are never
returned by a read.

## Snapshot mechanism

A snapshot is a JSON envelope with version 1, a CRC-32 of the payload, and a
payload of records. Keys and values are base64 encoded so arbitrary bytes round
trip. Expiries are absolute Unix milliseconds.

A successful mutation under the store lock runs this sequence:

1. Build the candidate map and enforce the key and byte limits.
2. Encode the candidate, sort the records by key, compute the CRC-32, and
   marshal the envelope.
3. Create a unique `.redwire-*.tmp` file in the snapshot directory, set mode
   `0600`, write the bytes, `fsync` the file, and close it.
4. `rename` the temporary file over the snapshot path. The rename is atomic on
   one filesystem.
5. `fsync` the parent directory, publish the candidate in memory, and let the
   server reply.

If a step before the rename fails, the temporary file is removed and the old
snapshot and in-memory state stay unchanged. If the directory `fsync` fails
after the rename, the command returns an error and the candidate is not
published, but the renamed snapshot may survive a crash. That snapshot is whole
and checksummed. No step exposes a torn file.

At startup `loadSnapshot` opens the file, rejects a non-regular file, applies a
size bound derived from the configured limits, and decodes with
`DisallowUnknownFields`. It then checks the version, the CRC-32, the key count,
the byte count, and duplicate keys. A truncated, corrupted, or trailing value is
an error, so the server refuses to start from a partial snapshot. Temporary
files left by a crash before the rename are removed when no snapshot path
exists; they are never recovery candidates.

Writes are serialized by the store lock. A second write that arrives during a
snapshot blocks until the first commit finishes and then snapshots a candidate
that includes the first write. Reads take the same lock, so a client cannot read
between the candidate construction and its publication. The design trades write
throughput for a simple guarantee: every successful write is a complete,
durable snapshot, and there is no append log to replay.

## Connections and shutdown

`internal/server` accepts from the listener, admits up to `MaxConnections`
clients, and starts one handler per connection. The handler applies a 30-second
read deadline to idle and partial commands and a 10-second write deadline to each
reply. A command over the protocol bounds gets one `ERR Protocol error` reply
and the connection closes. An unknown command or a wrong argument count gets an
error and the connection stays open.

`Close` stops the listener, closes active connections, and waits for handlers.
`SIGINT` and `SIGTERM` call the same path from `cmd/redwire`, so a clean stop
does not leave a partially written snapshot.
