# bgrun (Blood)

Idiomatic Blood port of [bgrun](../README.md): background process runner with a daemon, CLI, MCP server, and `pkg/tui` terminal UI.

## Layout

| Package | Name | Role |
|---|---|---|
| `proto/` | `bgrun.proto` | Wire/model types, JSON, schemas |
| `core/` | `bgrun.core` | Job state machine, store, config, IDs |
| `daemon/` | `bgrun.daemon` | Socket server, process supervision, logs, limits |
| `cli/` | `bgrun.cli` | CLI, MCP, daemon client, autostart |
| `tui/` | `bgrun.tui` | Terminal UI built on `pkg/tui` + `pkg/vt` |
| `static/` | | Checked-in man page, completions, schema assets |

## Build and test

```sh
export PATH="$HOME/.blood/bin:$PATH"
blood check
blood test
blood build bgrun.cli.main -o ./bgrun
blood build bgrun.daemon.main -o ./bgrun-daemon
```

Dependencies are Blood packages pinned by `package.lock`.
