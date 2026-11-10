# Limits

**English** | [العربية](ar/limits.md)

## Single node

redwire serves one keyspace from one process and persists it to one snapshot
file. There is no replication, cluster, shard, or shared-storage mode. The
server does not lock the snapshot file, so two processes must not open the same
path. Run one process per snapshot.

The default listen address is `127.0.0.1:6379`. The protocol has no AUTH, TLS,
ACL, or protected mode. Bind it to loopback or to a network you already trust,
and do not expose it to the internet.

## Memory bound

`-max-memory-bytes` defaults to 64 MiB and bounds the sum of live key and value
bytes. `-max-keys` defaults to 10,000 and bounds the number of live keys. A
mutation that would exceed either bound is rejected before it is committed, and
both memory and the snapshot stay unchanged.

The bound is on accounted data, not on process memory. A snapshot write also
allocates:

- a candidate map for the new state;
- a slice of snapshot records;
- base64 and JSON buffers for the full dataset;
- the temporary file write buffer;
- operating system page cache for the file.

A write can therefore use more process memory than `-max-memory-bytes`. The
bound is a limit on live key and value bytes, not a guarantee about resident set
size.

The protocol reader has separate limits: 1,024 array elements, 1 MiB per bulk
string, 2 MiB for a complete command, and 512 bytes per header line. The
connection limit defaults to 128. A connection is closed after 30 seconds idle
or mid-command, and a reply must be written within 10 seconds.

Expired keys are removed lazily. They do not count against the live limits after
they expire, but they can stay in the snapshot file until the next successful
mutation. The loader skips them, so they are never restored.

## Persistence model

Every successful mutation writes a complete snapshot synchronously:

1. Build and limit-check the candidate state.
2. Encode the versioned JSON envelope with a CRC-32.
3. Write a temporary file, `fsync` it, and close it.
4. `rename` it over the snapshot path.
5. `fsync` the parent directory, publish the candidate in memory, and reply.

The rename is atomic, so a crash leaves either the previous snapshot or the new
one, never a partial file. A crash before the rename leaves the old snapshot
intact. Startup refuses a truncated, corrupt, duplicate-key, or wrong-version
snapshot.

The persistence model has these limits:

- Every mutation rewrites the full dataset. Write cost grows with the number of
  live keys and the number of live bytes.
- There is no append-only log, write-ahead log, background checkpoint, or
  compaction. A restart reads the whole snapshot.
- One directory `fsync` failure after the rename is ambiguous: the command
  returns an error and the candidate is not published in memory, but the new
  snapshot can survive a crash. That file is whole and checksummed.
- The snapshot is not encrypted or signed beyond its CRC-32, which detects
  accidental corruption, not tampering.
- There is no file locking. A second process that opens the same snapshot can
  corrupt the expected single-writer model.
- The on-disk format is version 1. A format change requires a new version and a
  recovery policy.

## Hard bounds at a glance

| Bound | Default | Enforcement |
|---|---|---|
| Live keys | 10,000 | Mutation rejected with `ERR key limit exceeded` |
| Live key and value bytes | 64 MiB | Mutation rejected with `ERR memory limit exceeded` |
| Array elements per command | 1,024 | Protocol error, connection closes |
| Bulk string | 1 MiB | Protocol error, connection closes |
| Complete command | 2 MiB | Protocol error, connection closes |
| Header line | 512 bytes | Protocol error, connection closes |
| Connections | 128 | New connection gets `ERR connection limit exceeded` and closes |
| Idle or partial command | 30 seconds | Connection closes |
| Reply write | 10 seconds | Connection closes |
