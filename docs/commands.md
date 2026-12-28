# Command Reference

bgrun has 22 subcommands (20 user-facing, plus hidden `completions` and `mcp`). All commands return JSON to stdout when piped, or human-readable output when connected to a terminal.

The daemon auto-starts on the first CLI invocation. You don't need to manually start it.

---

## run

Start a background process.

```
bgrun run [OPTIONS] <cmd> [args...]
```

**Flags**

| Flag | Description |
|---|---|
| `--name <NAME>` | Named job (enables idempotent re-run; second `run --name X` returns the existing job if alive) |
| `--workspace <WS>` | Group jobs for batch operations |
| `--ready-when <PATTERN>` | Mark job `Ready` when a log line matches this substring |
| `--ready-when-regex <REGEX>` | Mark job `Ready` when a log line matches this regex |
| `--ready-when-port <PORT>` | Mark job `Ready` when TCP port `localhost:PORT` accepts connections |
| `--ready-when-url <URL>` | Mark job `Ready` when GET returns HTTP 2xx |
| `--ready-when-file <PATH>` | Mark job `Ready` when file exists |
| `--after <NAME>` | Wait for named job to reach `Ready` (or `Exited`/`Crashed`) before spawning |
| `--pty` | Kept for backwards compatibility — PTY is now the default for all jobs, so this flag is a no-op (still accepted). The PTY is allocated by bgrun's `portable-pty` library. **Known limitation:** programs that open their own PTY (e.g. `podman exec -it`, `ssh`, `docker attach`) may not work with `--pty` because the child's PTY is consumed by the inner command rather than bgrun's PTY master. |
| `--piped` / `--no-pty` | Run with piped stdout/stderr instead of a PTY (conflicts with `--pty`; automatically selected by `--sandbox`). |
| `--restart <POLICY>` | Restart policy: `never`, `on-crash` (non-zero exit / signal death), `on-failure` (also clean exits that never became `Ready`), `always` (any exit except an explicit kill). An explicit `kill` always wins. |
| `--backoff <DURATION>` | Base delay between restart attempts, e.g. `2s`, `5m`, `500ms` (default: `2s`, only with `--restart`). Doubles per consecutive failure, capped at 5 min. |
| `--max-retries <N>` | Give up after N consecutive restart attempts (docker-style max-retries; `0` = never restart). Counter resets after a healthy run (>10s). Unset = retry forever. |
| `--log-max-size <SIZE>` | Rotate `stdout.log` past this size (e.g. `10M`, `1G`, default `50M`) |
| `--log-keep <N>` | Retain N rotated files (`stdout.log.1`…; default 1, minimum 1) |
| `--memory-max <SIZE>` | Hard memory cap via cgroups v2, e.g. `512M` (Linux only; fails the run if unenforceable) |
| `--cpu-quota <PCT>` | CPU quota as percent of one CPU, e.g. `50` = half a CPU, `200` = two CPUs (Linux only) |
| `--pids-max <N>` | Cap tasks (processes + threads) in the job's cgroup (Linux only) |
| `--sandbox` | Isolate the job in new network + IPC namespaces (Linux only; piped mode is automatic). Rootless jobs additionally enter a user namespace with a self UID/GID map. The job sees loopback only — incompatible with `--pty`, network readiness/health checks, and `--allocate-port` (rejected client-side) |
| `--max-rss <MB>` | Kill the job if resident memory exceeds this threshold (checked every 1s) |
| `--max-runtime <D>` | Kill the job after this duration (e.g. `30s`, `5m`) |
| `--cols <N>` | PTY width in columns — PTY only (default), 80 by default |
| `--rows <N>` | PTY height in rows — PTY only (default), 24 by default |
| `--allocate-port <NAME>` | Allocate a free TCP port and set it as the environment variable `<NAME>` |
| `--health-check-url <URL>` | Poll an HTTP URL periodically for liveness after ready |
| `--health-check-port <PORT>` | Probe a TCP port periodically for liveness after ready |
| `--health-interval <SECS>` | Seconds between health checks (default: 10) |
| `--health-threshold <N>` | Consecutive health check failures before killing (default: 3) |
| `-e, --env <KEY=VAL>` | Environment variable for the job (repeatable) |
| `-C, --cwd <DIR>` | Working directory for the job (default: current directory) |
| `--replace` | Kill any existing alive job with the same `--name` before starting (requires `--name`) |
| `--wait` | Block until the job is `Ready` after starting (single-shot run+wait) |
| `--wait-timeout <D>` | Timeout for `--wait` (e.g. `30s`, `2m`, default: `60s`) |

Short flags: `-n` (`--name`), `-w` (`--workspace`), `-r` (`--ready-when`), `-e` (`--env`), `-C` (`--cwd`).

**Agent shortcut** — start and wait in one call instead of separate `run` + `wait`:

```bash
bgrun run -n server -r "listening on" --wait --wait-timeout 30s "npm run dev"
bgrun run -n worker -e QUEUE=jobs -e LOG_LEVEL=debug -C ./worker --replace "python worker.py"
```

**Examples**

```bash
# Simple background process
bgrun run "npm run dev"

# Named + readiness
bgrun run --name server --ready-when "listening on" "cargo run"

# With restart (3 attempts max, then stays crashed)
bgrun run --name worker --restart on-failure --max-retries 3 --backoff 5s "python worker.py"

# Depends on another job
bgrun run --name tests --after server "cargo test"

# PTY allocation (the default)
bgrun run "npm run dev"

# Piped stdout/stderr (opt out of PTY)
bgrun run --piped "npm run dev"
```

**Output** (JSON)

```json
{"id":"abc123","name":"server","workspace":null,"cmd":["cargo","run"],"pid":12345,"state":"running","started_at":"2026-05-31T00:00:00Z"}
```

If a named job is already running, the existing record is returned instead of spawning a duplicate.

---

## run-group

Start multiple named jobs in parallel. Each name is resolved from `bgrun.toml` (see [bgrun.toml Reference](bgrun-toml.md)). Jobs respect their `after` dependencies — the group waits for each job's dependencies before spawning it.

```
bgrun run-group <NAME> [NAME...]
```

**Examples**

```bash
# Start all jobs defined in bgrun.toml
bgrun run-group db server worker

# Start specific group
bgrun run-group server worker
```

**Output** (JSON)

```json
[
  {"id":"aaa","name":"server","state":"running",...},
  {"id":"bbb","name":"worker","state":"running",...}
]
```

---

## list

List all known jobs, or filter by workspace.

```
bgrun list [--workspace <WS>]
```

**Examples**

```bash
# All jobs
bgrun list

# Jobs in a specific workspace
bgrun list --workspace myapp
```

**Output** (JSON) — one JSON object per line (NDJSON):

```json
{"id":"abc","name":"server","workspace":"myapp","cmd":["cargo","run"],"pid":12345,"state":"running","started_at":"..."}
{"id":"def","name":"worker","workspace":"myapp","cmd":["python","worker.py"],"pid":12346,"state":"exited","started_at":"..."}
```

---

## status

Get the current state of a job.

```
bgrun status [<ID>] [--name <NAME>]
```

**Flags**

| Flag | Description |
|---|---|
| `--name / -n <NAME>` | Job name (alternative to positional ID) |

**Examples**

```bash
bgrun status abc123
bgrun status server  # works with names too
bgrun status --name server
```

**Output** (JSON)

```json
{"state":"running","exit_code":null,"ready_at":null,"restart_count":0,"last_diff_cursor":0}
```

| Field | Meaning |
|---|---|
| `state` | `Starting`, `Running`, `Ready`, `Exited`, `Crashed`, or `Killed` |
| `exit_code` | Process exit code (null while running) |
| `ready_at` | RFC 3339 timestamp when readiness check passed |
| `restart_count` | How many times the process has been restarted |
| `last_diff_cursor` | Byte offset for incremental log tailing |

---

## tail

Show the last N lines of a job's stdout/stderr log.

```
bgrun tail <ID> [--lines <N>] [--digest] [--level <LEVEL>] [--stream <S>] [--strip-ansi] [--follow] [--filter-regex <R>]
```

**Flags**

| Flag | Description |
|---|---|
| `--lines <N>` | Number of lines to show (default: 20) |
| `--digest` | Show summary instead of raw lines (error/warn count, last error) |
| `--level <LEVEL>` | Filter lines containing `error` or `warn` (case-insensitive) |
| `--stream <S>` | Filter by stream source (`stdout`, `stderr`, `pty`) |
| `--strip-ansi` | Strip ANSI escape codes from output |
| `--follow` | Follow new log lines in real time |
| `--filter-regex <R>` | Filter log lines matching a regex pattern |

**Examples**

```bash
# Last 10 lines
bgrun tail server --lines 10

# Digest summary
bgrun tail server --digest

# Show only lines containing "error"
bgrun tail server --level error
```

**Output** (JSON)

```json
{
  "lines": [
    {"line_number": 42, "content": "listening on :8080", "timestamp": null},
    {"line_number": 43, "content": "GET / 200 OK", "timestamp": null}
  ]
}
```

Human output colorizes errors in red and warnings in yellow.

---

## diff

Show log lines added since the last `diff` call (tracked via cursor).

```
bgrun diff <ID> [--lines <N>] [--stream <S>] [--strip-ansi] [--filter-regex <R>]
```

**Flags**

| Flag | Description |
|---|---|
| `--lines <N>` | Number of lines to show (unlimited if not set) |
| `--stream <S>` | Filter by stream source (`stdout`, `stderr`, `pty`) |
| `--strip-ansi` | Strip ANSI escape codes from output |
| `--filter-regex <R>` | Filter log lines matching a regex pattern |

**Examples**

```bash
# First call: all log content
bgrun diff server

# Later: only new lines since last call
bgrun diff server
```

**Output** (JSON)

```json
{
  "cursor": 2048,
  "lines": [
    {"line_number": 100, "content": "some new output", "timestamp": null}
  ]
}
```

---

## wait

Block until a job reaches `Ready` state, or a timeout elapses. If the job exits or crashes before becoming ready, returns immediately with the terminal state and exit code.

```
bgrun wait <ID> [--timeout <DURATION>]
```

**Examples**

```bash
# Wait up to 60s
bgrun wait server

# Wait up to 5 minutes
bgrun wait db --timeout 5m
```

**Output** (JSON)

```json
{"ready":true,"elapsed_ms":1234,"exit_code":null,"state":null}
```

If the job exits with code 0 before becoming Ready (pattern not matched):

```json
{"ready":false,"elapsed_ms":350,"exit_code":0,"state":"exited"}
```

If the job crashes before becoming Ready:

```json
{"ready":false,"elapsed_ms":150,"exit_code":1,"state":"crashed"}
```

If the timeout elapses while the job is still Running:

```json
{"ready":false,"elapsed_ms":60000,"exit_code":null,"state":null}
```

---

## kill

Terminate a job by ID, name, or entire workspace.

```
bgrun kill [<ID>] [--name <NAME>] [--workspace <WS>] [--force]
```

**Flags**

| Flag | Description |
|---|---|
| `--name / -n <NAME>` | Job name (alternative to positional ID) |
| `--workspace <WS>` | Kill all jobs in a workspace |
| `--force / -f` | Skip the confirmation prompt (also skipped automatically when stdin is not a TTY) |

Sends `SIGTERM` first, then `SIGKILL` after 5 seconds if the process hasn't exited. Sends to the entire process group, so child processes are cleaned up.

**Examples**

```bash
# Kill by ID
bgrun kill abc123

# Kill by name
bgrun kill server
bgrun kill --name server

# Kill all jobs in a workspace
bgrun kill --workspace myapp
```

**Output** (JSON) — single kill:

```json
{"killed":["abc123"]}
```

Workspace kill:

```json
{"killed":["abc123","def456"]}
```

---

## stop

Gracefully stop a job: `SIGTERM` (escalating to `SIGKILL` after the grace period), then mark it `Killed`.

```
bgrun stop <ID> [--timeout <DURATION>]
```

| Flag | Description |
|---|---|
| `--timeout <D>` | Grace period before `SIGKILL` escalation (e.g. `5s`, default: `10s`) |

Unlike `kill`, `stop` also works on terminal-state jobs (`Exited`/`Crashed`): marking them `Killed` suppresses any pending policy restarts, so `stop` can break an `--restart always` loop that `kill` refuses to touch.

```bash
bgrun stop server
bgrun stop server --timeout 5s
```

**Output** (JSON): `{"stopped":["abc123"]}`

---

## restart

Stop the live process (if any) and re-spawn the job from its stored definition — command, env, cwd, readiness, restart policy — returning the new record. No backoff is applied; the failure streak resets but the lifetime restart count is preserved.

```
bgrun restart <ID> [--timeout <DURATION>]
```

| Flag | Description |
|---|---|
| `--timeout <D>` | Grace period for stopping the old process (e.g. `5s`, default: `10s`) |

```bash
bgrun restart server
bgrun restart abc123 --timeout 5s
```

---

## export

Write a job's log history to a file — spanning rotated generations oldest-first (unlike `tail`/`diff`, which read only the live log).

```
bgrun export [<ID>] [--name <NAME>] [--file <PATH>] [--lines N] [--level L] [--stream S] [--strip-ansi] [--filter-regex <RE>] [--since <D>]
```

| Flag | Description |
|---|---|
| `--file <PATH>` | Destination (default: `./bgrun-<id>.log`). Relative paths resolve against your cwd |
| `--lines <N>` | Export only the last N matching lines (default: all) |
| `--level <L>` | Keep lines containing this substring (case-insensitive, e.g. `error`) |
| `--stream <S>` | Keep one stream: `stdout`, `stderr`, or `pty` |
| `--strip-ansi` | Strip ANSI escape codes |
| `--filter-regex <RE>` | Keep lines matching this regex (invalid patterns are an error) |
| `--since <D>` | Only entries from the recent past (e.g. `30m`, `2h`). Lines without a parseable timestamp are kept |

```bash
bgrun export server --file ./server.log --level error --since 1h
bgrun export abc123 --lines 200 --strip-ansi
```

**Output** (JSON): `{"path":"/abs/path/server.log","lines":142}`

---

## send

Write data to a job's stdin.

```
bgrun send <ID> [<DATA>] [--newline] [--enter]
```

**Flags**

| Flag | Description |
|---|---|
| `--newline` | Append a newline to the data *(deprecated: use `--enter` instead)* |
| `--enter` | Send just an Enter (newline), optionally with data |

**Examples**

```bash
# Send text
bgrun send server "/reload"

# Append newline
bgrun send server "/reload" --newline

# Send just Enter (press Return)
bgrun send server --enter

# Send text followed by Enter
bgrun send server "yes" --enter

# Using shell escape
bgrun send server $'yes\n'
```

**Output** (JSON)

```json
{"ok":true}
```

Works with both PTY (default) and piped jobs.

---

## stats

Show CPU and memory usage of a running process.

```
bgrun stats <ID>
```

**Examples**

```bash
bgrun stats server
```

**Output** (JSON)

```json
{"cpu_pct":2.4,"rss_mb":48,"uptime_secs":3600}
```

| Field | Meaning |
|---|---|
| `cpu_pct` | CPU usage percentage (across all cores) |
| `rss_mb` | Resident memory in MB |
| `uptime_secs` | Process uptime in seconds |

---

## skill

Install the embedded skill bundle to a target directory.

```
bgrun skill install <DIR>
```

**Examples**

```bash
bgrun skill install ~/.config/opencode/skills/bgrun
```

**Output**

```
Installed skill to /home/user/.config/opencode/skills/bgrun/SKILL.md
```

---

## attach

Attach to a PTY job's interactive terminal. Enables raw bidirectional communication with a process running in a pseudo-terminal.

```
bgrun attach <ID>
```

**Examples**

```bash
bgrun attach server
```

Once attached, the terminal enters raw mode:
- Keystrokes are forwarded to the PTY job's stdin.
- The job's PTY output is displayed live.
- **Ctrl+C** detaches without killing the job (unlike a normal terminal).
- **Ctrl+\** (SIGQUIT) is also forwarded but may terminate the job.
- Terminal resize events are forwarded to the PTY master.

The connection is closed automatically when the job exits.

---

## screen

Show last N lines from a job's in-memory ring buffer (non-blocking). Unlike `bgrun tail`, this reads from a live memory buffer rather than disk, making it suitable for rapid polling without I/O overhead.

```
bgrun screen <ID> [--lines <N>] [--strip-ansi]
```

**Flags**

| Flag | Description |
|---|---|
| `--lines <N>` | Number of lines to show (default: 20) |
| `--strip-ansi` | Strip ANSI escape codes (colors, cursor codes) from output |

**Examples**

```bash
# Last 20 lines
bgrun screen server

# Last 5 lines
bgrun screen server --lines 5
```

**Output** (JSON)

```json
["line 1", "line 2", "line 3"]
```

Human output prints each line directly.

---

## clean

Remove all terminated (crashed/exited/killed) jobs.

```
bgrun clean [--workspace <WS>] [--force]
```

**Flags**

| Flag | Description |
|---|---|
| `--workspace <WS>` | Only clean jobs in this workspace |
| `-f / --force` | Skip confirmation prompt |

**Examples**

```bash
# Remove all terminated jobs
bgrun clean

# Remove only terminated jobs in a workspace
bgrun clean --workspace myapp

# Skip confirmation
bgrun clean --force
```

**Output** (JSON)

```json
{"removed":["abc123","def456"]}
```

---

## expect

Wait for a pattern to appear in a job's log output. Returns when the pattern is found or the timeout expires.

```
bgrun expect <ID> <PATTERN> [--regex] [--timeout <DURATION>]
```

Interactive prompts (`>>> `, `password: `) never end with a newline, so they
sit in the reader's buffer instead of the log file — `expect` matches those
unflushed bytes directly and returns them with `"line_number": null`.

**Flags**

| Flag | Description |
|---|---|
| `--regex` | Treat pattern as a regular expression |
| `--timeout <D>` | Max wait time, e.g. `30s`, `5m` (default: `60s`) |

**Examples**

```bash
# Wait for substring
bgrun expect server "listening on"

# Wait for regex
bgrun expect server "http://localhost:\d+" --regex

# With custom timeout
bgrun expect server "ready" --timeout 10s
```

**Output** (JSON) — on match:

```json
{"matched":true,"line_number":42,"content":"listening on :8080"}
```

On timeout:

```json
{"matched":false,"line_number":null,"content":null}
```

---

## schema

Print JSON Schema (draft-07) for a command's argument struct. Designed for AI agents to discover the expected input shape at runtime.

```
bgrun schema <COMMAND>
```

Supported commands: `run`, `kill`, `tail`.

**Examples**

```bash
bgrun schema run
bgrun schema kill
bgrun schema tail
```

**Output** (JSON) — a standard JSON Schema document with `title`, `type`, `properties`, and `required` fields.

---

## completions (hidden)

Hidden subcommand for shell autocomplete scripts. Prints tab-separated job information for shell tab-completion, or generates full completion scripts.

```
bgrun completions --active-ids
bgrun completions --workspaces
bgrun completions --shell fish
bgrun completions --shell bash
bgrun completions --shell zsh
```

**Flags**

| Flag | Description |
|------|-------------|
| `--active-ids` | Print active short IDs with state descriptions |
| `--workspaces` | Print unique active workspaces |
| `--shell <fish\|bash\|zsh>` | Generate a complete completion script for the given shell |

**Installation**

```fish
# Fish
bgrun completions --shell fish > ~/.config/fish/completions/bgrun.fish

# Bash
bgrun completions --shell bash | sudo tee /etc/bash_completion.d/bgrun

# Zsh
bgrun completions --shell zsh > /usr/local/share/zsh/site-functions/_bgrun
```

**Dynamic completion integration**

The `--active-ids` and `--workspaces` flags produce live data from the daemon, used by shell functions:

```fish
# In ~/.config/fish/completions/bgrun.fish:
complete -c bgrun -n "__fish_seen_subcommand_from status kill wait tail diff send stats attach expect" -a "(bgrun completions --active-ids)"
complete -c bgrun -n "__fish_seen_subcommand_from list kill; and __fish_prev_arg_in --workspace" -a "(bgrun completions --workspaces)"
```

---

## mcp

Stateless stdio MCP (Model Context Protocol) server for agent integrations. Speaks JSON-RPC 2.0 over stdin/stdout (newline-delimited frames) and bridges to the daemon over its Unix socket. The daemon auto-starts on the first tool call.

```
bgrun mcp
```

`mcp` is not an interactive command: its stdout carries only JSON-RPC frames, so it is meant to be spawned by an MCP client (editor, agent harness) with `bgrun mcp` as the server command. All responses are text content; daemon-side failures come back as tool results with `isError: true`, while malformed requests return JSON-RPC errors (`-32700` parse, `-32601` unknown method, `-32602` invalid params).

Requests are handled **one at a time**, in the order received. A long-running tool (`wait`, `expect`) therefore blocks every later call until it returns, and there is no cancellation path — prefer `diff` polling for anything that must interleave with other calls.

**Methods**

| Method | Behavior |
|---|---|
| `initialize` | Negotiates the protocol version (`2025-06-18`, `2025-03-26`, `2024-11-05`) and reports server info + tool capabilities |
| `notifications/initialized` | Accepted silently (no reply) |
| `ping` | Replies with an empty result |
| `tools/list` | Lists the 15 tools below with JSON Schema inputs |
| `tools/call` | Executes a tool against the daemon; stateless (fresh connection per call) |

**Tools**

| Tool | Maps to | Notes |
|---|---|---|
| `run` | `bgrun run` | Takes `RunArgs` (same fields as the schema command); single-word `cmd` entries resolve against `bgrun.toml` jobs. `wait: true` folds run+wait into one call |
| `list` | `list` | Optional `workspace` filter; trimmed fields by default, `verbose: true` for full records |
| `status` | `status` | `id` accepts job ID or name handle |
| `kill` | `kill` | SIGTERM first, escalating to SIGKILL; `id`, or `workspace` to kill every job in a workspace |
| `stop` | `stop` | Graceful: SIGTERM then SIGKILL after `timeout_ms` (default 10000) |
| `restart` | `restart` | Stop (if alive) then re-spawn from the stored definition |
| `tail` | `tail` | `lines` (capped at 1000), `level`, `stream`, `filter_regex`, `digest`, `strip_ansi`; `digest` without `lines` returns only the summary; no follow (stateless) |
| `diff` | `diff` | Incremental poll: returns only lines added since the previous `diff` call for that job |
| `wait` | `wait` | Blocks until ready/terminal/`timeout_ms` (default 60000) |
| `send` | `send` | Writes to a PTY job's stdin (append `\n` for Enter) |
| `stats` | `stats` | CPU %, RSS MB, uptime |
| `run_group` | `run-group` | `jobs` is an array of `run` argument objects |
| `expect` | `expect` | Block until `pattern` (substring or regex) appears in the log |
| `screen` | `screen` | Last N rendered rows from a PTY job's screen buffer |
| `clean` | `clean` | Removes terminal-state jobs, optional `workspace` scope |

Not exposed as tools: `attach`, log streaming, and `resize` need a hijacked, long-lived connection (poll `diff` instead), and `export` writes to a caller-supplied path on the host filesystem, so it stays CLI-only.

**Example session**

```bash
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26"}}' \
  '{"jsonrpc":"2.0","method":"notifications/initialized"}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
  '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"list","arguments":{}}}' \
  | bgrun mcp
```

---

## Interactive TUI

Running `bgrun tui` (or `bgrun -i`) opens a full-screen TUI:

- **Job rail** — live list with state, PID and PTY/piped mode; `b` toggles the rail for a full-width terminal
- **Embedded terminal** — live PTY output (buffered bytes replayed on attach) or replayed logs for piped/exited jobs, with ANSI colors and scrollback
- **Normal mode** — `j`/`k` navigate, `Enter`/`i` type into a live PTY, `PageUp`/`PageDown` scroll through scrollback
- **Shortcuts** — `Ctrl+K` / `:` command palette, `n` new job, `r` restart, `s` stop, `K` kill, `l` logs/diff, `c` clean terminated, `?` help, `q` quit
- **Typing mode** — keystrokes go straight to the job's PTY; `Ctrl+P` then `Ctrl+Q` detaches
- **Palette & overlays** — fuzzy command palette, prompts for new job/export path/workspace filter/log search, and digest/logs/inspect/help overlays
- **Settings (`,`)** — live theme, chrome, sidebar width, default I/O, mouse, cursor, and polling controls; preferences persist across launches
- **Mouse** — click or scroll the job rail, scroll stage scrollback in VIEW mode, and scroll the logs overlay

Quitting the TUI does not stop the daemon or any jobs.

### TUI settings

Settings are stored in `~/.config/bgrun/tui.toml` (or the platform config directory). Missing or invalid files fall back to defaults.

```toml
theme = "terminal"          # see theme catalog below
chrome = "rounded"          # rounded | minimal | borderless
sidebar_width = 28          # 24 | 28 | 34
default_pty = true
mouse = true
view_cursor = "hidden"      # hidden | dim
poll_ms = 1000              # 500 | 1000 | 2000
```

The default `terminal` theme inherits the terminal's foreground, background, and transparency instead of painting an opaque surface.

### Theme catalog

Theme names are the values accepted by `theme` in `tui.toml`:

- **Core:** `terminal`, `dark`, `high-contrast`
- **Catppuccin:** `catppuccin-mocha` (also accepts `catppuccin`), `catppuccin-macchiato`, `catppuccin-frappe`, `catppuccin-latte`
- **Dark favorites:** `dracula`, `tokyo-night`, `nord`, `gruvbox-dark`, `solarized-dark`, `rose-pine`, `rose-pine-moon`, `one-dark`, `github-dark`, `monokai`, `material-dark`, `ayu-dark`, `ayu-mirage`, `kanagawa`, `everforest`, `oxocarbon`, `poimandres`, `night-fox`, `synthwave-84`
- **Light themes:** `gruvbox-light`, `solarized-light`, `rose-pine-dawn`, `github-light`

Every opaque palette defines semantic accent, success, warning, error, border, muted-text, popup, and selection colors. The palette tests enforce readable foreground, popup, muted-text, accent, status, and selection contrast.

---

## ID resolution

All commands that accept a job ID also accept:
- **Full UUID** — the canonical job identifier
- **Job name** — as set with `--name`
- **Unique prefix** — at least 4 characters of the UUID that match exactly one job

```bash
bgrun status abc1          # prefix match
bgrun status my-server     # name match
bgrun status abc12345...   # full UUID
```

---

## Job States

Jobs transition through these states:

```
Starting ──► Running ──► Ready
   │            │
   ▼            ▼
 Exited       Crashed    (non-zero exit / SIGKILL)
                  Killed  (explicit kill)
```

A job in any of `Starting`, `Running`, or `Ready` is considered "alive." `Exited`, `Crashed`, and `Killed` are terminal states.
