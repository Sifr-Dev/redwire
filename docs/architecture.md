# Architecture

| Path | Responsibility |
|---|---|
| `internal/resp` | Bounded RESP2 reader and writer, protocol tests, fuzz target |
| `internal/store` | Store, TTL, snapshot encoding and decoding, fault injection |
| `internal/server` | TCP admission, deadlines, dispatch, shutdown |
| `cmd/redwire` | `server` and `cli` entry points |

## Durability

Every successful mutation runs the same five steps:

1. Check the live key and byte limits and build a candidate state.
2. Write a uniquely named temp file in the snapshot directory, `fsync`, close.
3. Atomically `rename` over the configured snapshot on the same filesystem.
4. `fsync` the parent directory so the rename itself is durable.
5. Publish the candidate in memory and acknowledge the client.

Reads never wait for a background checkpoint. Writes are serialised, and each one
copies and syncs the full dataset. There is no append log replay and no
compaction.

A write, `fsync` or rename error leaves memory and the previous snapshot
unchanged and rejects the mutation. An error while opening or syncing the
directory after the rename is the one ambiguous case: the command returns an
error and the candidate is not published, but the renamed snapshot can still
survive a crash. It is whole and checksummed, never torn.

The tests inject failures at each step. They do not simulate power loss, and
recovery after `SIGKILL` is not claimed beyond the protocol above.

## Snapshot format

JSON, version 1, with base64 encoded keys and values, absolute expiries and a
CRC-32 over the payload. At startup the decoder rejects duplicate keys, data
above the limits, truncation and checksum failures instead of loading part of a
file.

## Expiry

Expiry is absolute and lazy. `TTL` rounds up, `PTTL` rounds down, `-1` means no
expiry and `-2` means the key is absent. A non-positive `PEXPIRE` deletes the key
and counts as an effective mutation. Expired values may stay on disk until the
next effective mutation, but are never returned or restored.

## Connections

`internal/server` accepts from the listener, applies a 30-second read deadline
for idle and partial commands and a 10-second write deadline, then dispatches to
the store. Limits are `-max-keys`, `-max-memory-bytes` and `-max-connections`,
and the protocol reader caps a command at 1,024 elements, 1 MiB per bulk and
2 MiB in total. SIGINT and SIGTERM stop the listener, close clients, wait for
handlers and exit zero.
