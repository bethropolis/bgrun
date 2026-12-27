# bgrun (Blood)

The Blood implementation of [bgrun](../README.md): a background process runner
for AI-agent workflows, with a daemon, CLI, stateless MCP server, and a
full-screen TUI. The Rust crates in `../crates/` remain as the legacy reference
implementation.

## Packages

| Package | Namespace | Role |
|---|---|---|
| `proto/` | `bgrun.proto` | Wire/model types, JSON codecs, command/response shapes |
| `core/` | `bgrun.core` | Job state machine, store, `bgrun.toml`, paths, IDs, shlex |
| `daemon/` | `bgrun.daemon` | Unix-socket server, process supervision, logs, readiness, limits, stats |
| `cli/` | `bgrun.cli` | CLI, MCP server, daemon client, autostart, schemas, completions data |
| `tui/` | `bgrun.tui` | Terminal UI built on `pkg/tui` + `pkg/vt` |
| `static/` | | Checked-in man page, shell completions, JSON schema assets |

`proto` and `core` are pure (`caps: []`); OS effects live in `daemon`, `cli`,
and `tui`.

## Architecture

### Wire protocol

The daemon speaks newline-delimited JSON over a Unix socket. An ordinary
request is one line:

```json
{"id":"req-1","command":"Run","args":{"cmd":["sleep","5"]}}
```

and the reply is one line:

```json
{"id":"req-1","ok":true,"data":{"id":"..."},"error":null}
```

Commands, arguments, and results are the `bgrun.proto` types, so the CLI, MCP
server, TUI, and tests share one codec. `Attach` and `StreamLogs` hijack the
connection after an ack: raw PTY bytes or NDJSON log frames follow on the same
socket until the client disconnects.

### Paths and lifecycle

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

### Job supervision

One daemon process supervises every job from a single event loop built on
`std.sync.IoSlot` and `wait_any`: the listener, signal watcher, Linux `SIGCHLD`
signalfd, wake eventfd, child pipes, and PTY masters are readiness sources, and
absolute deadlines drive readiness, health, restart, runtime, RSS, and
kill-escalation timers. There is no fixed tick loop; when idle the daemon burns
no CPU (only a once-per-second scope-cancellation recheck wakes it).

Piped children use raw POSIX pipes with nonblocking parent ends and
`posix_spawnp`; PTYs use the shared `pty` package. Connection handlers and job
commands enqueue work in shared state and wake the supervisor through one
eventfd, so there are no per-job async tasks. Jobs move through
`starting -> running -> ready -> exited/crashed/killed`, with restart policies
`never`, `on-crash`, `on-failure`, and `always`, plus backoff and max-retries.
Jobs get a PTY by default (`--piped`/`--no-pty` for pipes). cgroup v2 memory,
CPU, and pids limits and `--sandbox` (new network+IPC namespaces, plus a user
namespace when rootless) are applied at spawn; when they cannot be applied the
job fails loudly instead of running unconstrained. Persisted jobs are re-adopted
on daemon start.

### Logs and readiness

Each job's output is written as NDJSON log lines (line number, content,
timestamp, stream) and rotated by size and keep count, while an in-memory screen
buffer keeps the latest terminal rows and partial lines. Consumers use `tail`,
`diff` (per-job cursor), `screen`, `export`, and streaming log subscriptions.

Readiness strategies are log substring, log regex, TCP port, HTTP poll, and file
exists; health checks reuse them. `wait` blocks until ready, terminal state, or
timeout. `expect` matches log lines, or unflushed prompt bytes, by substring or
regex.

### TUI

`bgrun tui` runs a full-screen interface on `pkg/tui` + `pkg/vt`: job rail,
embedded terminal stage, log view, command palette, settings overlay, themes,
and mouse support. The default theme (`terminal`) inherits the terminal's
default foreground/background, transparency, and ANSI palette, and uses the
OSC 11 / DEC 2031 background report to adapt muted text to light backgrounds.
Settings live in `$XDG_CONFIG_HOME/bgrun/tui.toml`. Quitting the TUI leaves the
daemon and all jobs running.

## Build and test

Blood 0.0.19 is expected at `~/.blood/bin/blood`; dependencies are Blood
packages pinned by `package.lock`. `build.sh` fetches them with
`blood pkg fetch` before checking and testing.

```sh
./build.sh          # fetch deps, check, test, build both binaries
blood check
blood test          # 291 tests
blood lint
```

`build.sh` writes `target/bgrun` (CLI) and `target/bgrun-daemon` (daemon);
`target/` is gitignored. The repository's `../install.sh` builds and installs
the same binaries into `~/.local/bin`. To build by hand:

```sh
blood build bgrun.cli.main -o target/bgrun
blood build bgrun.daemon.main -o target/bgrun-daemon
```

## Usage

```sh
bgrun run --name web --ready-when "Listening on" -- python -m http.server
bgrun list
bgrun status web
bgrun tail web --lines 100
bgrun send web "GET / HTTP/1.0"$'\r\n\r\n'
bgrun expect web "200 OK" --timeout 5s
bgrun screen web
bgrun stats web
bgrun diff web
bgrun wait web --timeout 30s
bgrun stop web
bgrun clean --force
bgrun tui
bgrun mcp            # stateless stdio MCP server
```

Named jobs can come from `bgrun.toml` (searched upward from the working
directory, stopping at `.git`):

```toml
[jobs.web]
cmd = "python -m http.server 8000"
ready-when = "Serving HTTP"
restart = "on-crash"
```

then `bgrun run web`.

## Preserved contracts

- CLI: the Rust command surface, flags, and defaults (22 subcommands; `help`
  is generated by `std.cli`).
- `bgrun.toml`: same keys, defaults, and error messages.
- MCP: the same 15 tools with their schemas, plus the 64 KiB text and 1000-line
  ceilings.
- JSON output: same field names and values as the Rust implementation (object
  key order is alphabetical).
- `schema`, `completions`, and man-page output stay in parity with the checked-in
  assets under `static/`.

## Known deviations and deferred items

- Readiness HTTP probes are plain HTTP only (no TLS).
- The sandbox uses `unshare`-style namespaces instead of a `pre_exec` hook.
- The daemon does not re-detach itself; the CLI spawns it detached and
  autostart goes through `sh`/`setsid`.
- Job ids are random hex shaped like UUIDs, not RFC 4122 (version/variant bits
  are not set).
- Supervision is a single event-driven loop rather than per-job async tasks;
  non-Linux hosts fall back to timed signal/reap checks.
- `Stats.cpu_pct` is a lifetime average, not an instantaneous sample.
- `BGRUN_LOG` is not ported.
- `attach` does not forward `SIGWINCH` resizes, and `wait`/`expect` lack a
  Ctrl+C handler.
- `completions` is visible in help (the Rust CLI hides it).
- Help is derived from `std.cli`, not the custom grouped color renderer.
- JSON object key order is alphabetical.
- TUI deferred items: daemon autostart is handled by the CLI; no live
  mouse-capture toggle; regex filters and `Diff` are not exposed; the attach
  write half uses `Send` RPCs; no kitty graphics or hyperlinks.
- cgroup and sandbox setup fail loudly when unavailable rather than degrading
  silently.

## Testing

See [TESTING.md](TESTING.md) for the unit suite, the daemon smoke harness, and
manual CLI/TUI runs.
