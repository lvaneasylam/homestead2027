#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
download=(curl -fsSL --connect-timeout 10 --speed-time 20 --speed-limit 1024 --max-time 360 --retry 1 --retry-all-errors)
apt-get install -y --no-remove build-essential pkg-config git ca-certificates
requested=${version:-1.27.5}
arch=$(dpkg --print-architecture)
marker=/etc/homestead/go-request
active=$(/usr/local/go/bin/go version 2>/dev/null | awk '{print $3}' || true)
if [[ $requested == latest && -s $marker && $(cat "$marker") == latest && -n $active ]]; then
    version=${active#go}
elif [[ $requested == latest ]]; then
    version=$("${download[@]}" 'https://go.dev/dl/?mode=json' | jq -er 'first(.[] | select(.stable)).version | ltrimstr("go")')
else
    version=$requested
fi
[[ $version =~ ^1\.[0-9]+\.[0-9]+$ ]] || exit 2
if [[ $active != go$version ]]; then
    file="go$version.linux-$arch.tar.gz"
    case "$version-$arch" in
        1.27.5-arm64) digest=6646f0fca41f88090aef3ebbfc2b93a80b33c329f16f8a140302809eea0ebbdb ;;
        1.27.5-amd64) digest=174b28eaedab04ef98bf14ee72d24122d14f66fcde618c76028b61d9f88fff91 ;;
        *) digest=$("${download[@]}" 'https://go.dev/dl/?mode=json&include=all' | jq -er --arg file "$file" '.[] | .files[] | select(.filename == $file) | .sha256') ;;
    esac
    [[ $digest =~ ^[0-9a-f]{64}$ ]]
    dist=$(mktemp -d /usr/local/lib/homestead/go-XXXXXX)
    verified() { printf '%s  %s\n' "$digest" "$dist/$file" | sha256sum -c -; }
    cache=/vagrant/.cache
    if [[ -f $cache/$file && ! -L $cache && ! -L $cache/$file ]] &&
       sudo -Hu vagrant cat "$cache/$file" > "$dist/$file" && verified; then
        echo 'Using verified Go archive'
    else
        ("${download[@]}" "https://mirrors.aliyun.com/golang/$file" -o "$dist/$file" && verified) ||
            { "${download[@]}" "https://go.dev/dl/$file" -o "$dist/$file" && verified; } || exit 1
        # Optional shared cache. Never write to the host as root or follow a cache symlink.
        if mountpoint -q /vagrant && [[ ! -L $cache ]]; then
            sudo -Hu vagrant bash -ec 'mkdir -p "$1"; cd -P "$1"; test "$PWD" = "$1"; tmp=$(mktemp .go-XXXXXXXX); cat > "$tmp"; mv -T "$tmp" "$2"' \
                cache "$cache" "$file" < "$dist/$file" || echo 'Shared Go cache not writable; skipping.' >&2
        fi
    fi
    tar xzf "$dist/$file" -C "$dist"
    "$dist/go/bin/go" version | grep -F "go$version "
    rm -f "$dist/$file"
    chmod 0755 "$dist"
    if [[ -d /usr/local/go && ! -L /usr/local/go ]]; then echo 'Unmanaged Go installation; refusing to overwrite.' >&2; exit 1; fi
    ln -sfnT "$dist/go" /usr/local/go
    for bin in go gofmt; do ln -sfn "/usr/local/go/bin/$bin" "/usr/local/bin/$bin"; done
fi
printf '%s\n' "$requested" > "$marker"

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
