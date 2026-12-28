#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get install -y --no-remove golang-go build-essential pkg-config git ca-certificates

# Exercise the installed toolchain as the project user, without fetching modules.
sudo -Hu vagrant bash -eu <<'CHECK_GO'
cd "$HOME"
go version
work=$(mktemp -d)
trap 'rm -f "$work/probe.go" "$work/probe"; rmdir "$work"' EXIT
cd "$work"
cat > probe.go <<'GO'
package main

// static int check(void) { return 42; }
import "C"

func main() {
    if C.check() != 42 { panic("cgo check failed") }
}
GO
GOTOOLCHAIN=local CGO_ENABLED=1 go build -o probe probe.go
./probe
echo 'Go + cgo build and run OK'
line='export PATH="$PATH:$HOME/go/bin"'
grep -Fxq "$line" "$HOME/.profile" || printf '\n%s\n' "$line" >> "$HOME/.profile"
CHECK_GO
