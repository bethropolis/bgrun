# Testing the Blood port

All commands run from `blood/` with `blood` on `PATH`
(`export PATH="$HOME/.blood/bin:$PATH"`).

## Unit tests

```sh
blood check                     # type/effect check
blood test                      # 291 tests
blood test -k "run args"         # filter by substring
blood test --list               # list matching tests
blood test -k "mcp" --show-output --trace
```

The suite covers the pure packages (`proto`, `core`) and the effectful ones
(`daemon`, `cli`, `tui`): wire round-trips, state transitions, config and CLI
parsing, log filtering, readiness parsing, MCP mapping, and TUI view/state
tests. Tests live beside their code as `*_tests.blood`.

## Build

```sh
./build.sh
```

runs `blood pkg fetch`, check, test, and builds:

- `target/bgrun` (`bgrun.cli.main`)
- `target/bgrun-daemon` (`bgrun.daemon.main`)

Override the compiler with `BLOOD=/path/to/blood ./build.sh`.

## Daemon smoke test

The daemon is an NDJSON Unix-socket server, so it can be driven directly. Use
throwaway XDG directories so the test never touches real state:

```sh
tmp=$(mktemp -d)
export XDG_RUNTIME_DIR=$tmp/run XDG_DATA_HOME=$tmp/data HOME=$tmp/home
export BGRUN_IDLE_TIMEOUT=0        # keep the daemon up for the whole run
mkdir -p "$XDG_RUNTIME_DIR" "$XDG_DATA_HOME" "$HOME"
target/bgrun-daemon &             # socket at $XDG_RUNTIME_DIR/bgrun/daemon.sock
```

Send a request with Python (or `socat`):

```sh
python3 - <<'PY'
import json, socket, os
sock = os.path.join(os.environ["XDG_RUNTIME_DIR"], "bgrun", "daemon.sock")
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM); s.connect(sock)
s.sendall(json.dumps({"id": "1", "command": "List", "args": {"workspace": None}}).encode() + b"\n")
print(s.makefile("rb").readline().decode())
PY
```

A full harness (run, list, status, tail, send, wait, stats, kill, clean) can be
pointed at either binary:

```sh
python3 /tmp/opencode/smoke_daemon.py target/bgrun-daemon
```

## CLI end to end

With the same throwaway environment, the CLI autostarts the daemon:

```sh
target/bgrun run --name e2e -- sh -c 'echo hello; sleep 3'
target/bgrun list
target/bgrun status e2e
target/bgrun tail e2e
target/bgrun stop e2e
target/bgrun clean --force
```

`bgrun.toml` resolution can be checked from a temp directory containing:

```toml
[jobs.greet]
cmd = "sh -c 'echo hi-from-config'"
pty = false
```

then `target/bgrun run greet && target/bgrun tail greet`.

MCP needs no daemon for `tools/list`:

```sh
printf '{"jsonrpc":"2.0","id":1,"method":"tools/list"}\n' | target/bgrun mcp
```

## TUI

The TUI needs a real terminal:

```sh
target/bgrun tui
```

Start a job elsewhere (`target/bgrun run ...`) or from the TUI's palette, then
check the rail, stage, log view, settings overlay, and mouse handling. Quitting
leaves the daemon and jobs running. Settings are read from
`$XDG_CONFIG_HOME/bgrun/tui.toml`.
