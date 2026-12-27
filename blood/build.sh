#!/bin/sh
# Check, test, and build the Blood port of bgrun.
#
# Outputs:
#   target/bgrun         CLI
#   target/bgrun-daemon  daemon
#
# Override the compiler with BLOOD=/path/to/blood.
set -eu

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
cd "$here"

BLOOD=${BLOOD:-$HOME/.blood/bin/blood}

mkdir -p target

"$BLOOD" pkg fetch
"$BLOOD" check
"$BLOOD" test
"$BLOOD" build bgrun.cli.main -o target/bgrun
"$BLOOD" build bgrun.daemon.main -o target/bgrun-daemon

printf 'built %s and %s\n' "$here/target/bgrun" "$here/target/bgrun-daemon"
