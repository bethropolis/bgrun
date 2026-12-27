# Architecture

bgrun is implemented in Blood under `blood/`. The daemon and CLI are separate
processes that communicate over a Unix socket using newline-delimited JSON
(NDJSON). The Rust crates in `crates/` are kept as the legacy reference
implementation.

## Package layout

- **`blood/proto`** (`bgrun.proto`) — zero effects. Wire/model types, JSON
  codecs, command and response shapes.
- **`blood/core`** (`bgrun.core`) — zero effects. Job state machine, store,
  `bgrun.toml`, paths, IDs, and shell quoting.
- **`blood/daemon`** (`bgrun.daemon`) — Unix-socket server, process
  supervision, logs, readiness, limits, and stats.
- **`blood/cli`** (`bgrun.cli`) — user-facing CLI, MCP server, daemon client,
  daemon autostart, schemas, and completions.
- **`blood/tui`** (`bgrun.tui`) — full-screen terminal UI built on `pkg/tui`
  and `pkg/vt`.
- **`blood/static`** — checked-in man page, shell completions, and skill/docs
  assets.

`proto` and `core` declare `caps: []`; OS effects live in `daemon`, `cli`, and
`tui`.

## Protocol

The daemon listens on a Unix socket and accepts one JSON request per line:

```json
{"id":"req-1","command":"Run","args":{"cmd":["sleep","5"]}}
```

Replies are one JSON object per line:

```json
{"id":"req-1","ok":true,"data":{"id":"..."},"error":null}
```

Commands, arguments, and results are the `bgrun.proto` types shared by the CLI,
MCP server, TUI, and tests. `Attach` and `StreamLogs` hijack the connection
after an ack: raw PTY bytes or NDJSON log frames follow on the same socket until
the client disconnects.

## Paths and lifecycle

- Socket: `$XDG_RUNTIME_DIR/bgrun/daemon.sock`, falling back to
  `/tmp/bgrun-<uid>/daemon.sock`.
- State: `$XDG_DATA_HOME/bgrun` (or `$HOME/.local/share/bgrun`), with one
  directory per job under `jobs/<id>/` holding `meta.json`, `status.json`,
  `stdout.log`, and rotated logs. The daemon also keeps `daemon.pid`,
  `daemon.log`, and an audit log.
- The CLI autostarts the daemon when the socket is not connectable. It spawns
  the sibling `bgrun-daemon` binary through `/bin/sh` + `setsid`, detached with
  `BGRUN_DAEMONIZED=1` and output redirected to `daemon.log`, then waits up to
  five seconds for the socket. The daemon never re-detaches itself.
- The daemon shuts down on `INT`/`TERM` (terminating jobs with `TERM`, then
  `KILL`), ignores `HUP`, and exits after `BGRUN_IDLE_TIMEOUT` seconds with no
  live jobs (default 60; `0` disables).

## Job supervision

One daemon process supervises every job from a single event loop built on
`std.sync.IoSlot` and `wait_any`: the listener, signal watcher, Linux `SIGCHLD`
signalfd, wake eventfd, child pipes, and PTY masters are readiness sources, and
absolute deadlines drive readiness, health, restart, runtime, RSS, and
kill-escalation timers. There is no fixed tick loop; when idle the daemon burns
no CPU apart from a once-per-second scope-cancellation recheck.

Piped children use raw POSIX pipes with nonblocking parent ends and
`posix_spawnp`; PTYs use the shared `pty` package. Connection handlers and job
commands enqueue work in shared state and wake the supervisor through one
eventfd, so there are no per-job async tasks. Jobs move through
`starting -> running -> ready -> exited/crashed/killed`, with restart policies
`never`, `on-crash`, `on-failure`, and `always`, plus backoff and max-retries.
Jobs get a PTY by default (`--piped`/`--no-pty` for pipes). cgroup v2 memory,
CPU, and pids limits and `--sandbox` (new network and IPC namespaces, plus a
user namespace when rootless) are applied at spawn; when they cannot be applied
the job fails loudly instead of running unconstrained. Persisted jobs are
re-adopted on daemon start.

## Logs and readiness

Each job's output is written as NDJSON log lines (line number, content,
timestamp, stream) and rotated by size and keep count, while an in-memory
screen buffer keeps the latest terminal rows and partial lines. Consumers use
`tail`, `diff` (per-job cursor), `screen`, `export`, and streaming log
subscriptions.

Readiness strategies are log substring, log regex, TCP port, HTTP poll, and
file exists; health checks reuse them. `wait` blocks until ready, terminal
state, or timeout. `expect` matches log lines, or unflushed prompt bytes, by
substring or regex.

## TUI

`bgrun tui` runs a full-screen interface on `pkg/tui` + `pkg/vt`: job rail,
embedded terminal stage, log view, command palette, settings overlay, themes,
and mouse support. The default theme (`terminal`) inherits the terminal's
default foreground/background, transparency, and ANSI palette, and uses the
OSC 11 / DEC 2031 background report to adapt muted text to light backgrounds.
Settings live in `$XDG_CONFIG_HOME/bgrun/tui.toml`. Quitting the TUI leaves the
daemon and all jobs running.

## More detail

See `blood/README.md` in the repository for the preserved contracts, known
deviations, and build instructions, and `blood/TESTING.md` for the test suite
and smoke harnesses.
