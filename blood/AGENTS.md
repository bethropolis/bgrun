# bgrun — Blood port

This is the idiomatic Blood implementation of bgrun, living beside the original Rust crates.

- Compiler: `~/.blood/bin/blood` (0.0.19). Run `blood check`, `blood test`, `blood lint`, and `blood build <entry> -o <path>` from `blood/` or a member package.
- Workspace members: `proto` (`bgrun.proto`), `core` (`bgrun.core`), `daemon` (`bgrun.daemon`), `cli` (`bgrun.cli`), `tui` (`bgrun.tui`).
- Keep `proto` and `core` pure (`caps: []`); OS effects belong in `daemon`, `cli`, and `tui`.
- Preserve user-facing contracts: CLI command/flag surface, `bgrun.toml`, MCP tool names/limits, JSON output fields, and job state directory layout.
- Write idiomatic Blood: explicit `needs`/`fails`, `provide` layers at roots, linear handles with `defer`, no ambient mutable globals, one statement per line, `Option.Some`/`.None` constructors.
- Reference Rust implementation: `../crates/`. Upstream Blood checkout: `/home/bet/Projects/blood/anomaly-blood`.
- Run `blood guide` for language conventions and `blood map`/`blood show` for exact std API signatures.
