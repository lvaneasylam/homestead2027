#!/usr/bin/env bash
# Creates a new build VM and a separate test VM. Never destroy an existing VM.
set -euo pipefail
cd "$(dirname "$0")/.."
target=${1:?Choose parallels, virtualbox or vmware}
case $target in
    parallels) provider=parallels; command -v prlctl ;;
    virtualbox) provider=virtualbox; command -v VBoxManage ;;
    vmware) provider=vmware_desktop; command -v vmrun || test -x '/Applications/VMware Fusion.app/Contents/Library/vmrun' ;;
    *) exit 2 ;;
esac
case $(uname -m) in
    arm64|aarch64) arch=arm64 ;;
    x86_64|amd64) arch=amd64 ;;
    *) exit 2 ;;
esac
command -v ruby python3 vagrant
plugins=$(vagrant plugin list)
case $target in
    parallels) grep -q '^vagrant-parallels ' <<< "$plugins" ;;
    vmware) grep -q '^vagrant-vmware-desktop ' <<< "$plugins" ;;
esac
base="builds/homestead-15.0.0-$arch-$target.box"
if [[ -e $base || -e $base.json ]]; then
    echo "Output already exists: $base. See docs/BUILD.md to resume." >&2
    exit 1
fi
bash "tests/check.sh"
bash "settler/build.sh" init
bash "settler/build.sh" build "$target" "$arch"
vagrant box add "$PWD/$base.json" --provider "$provider" --box-version 15.0.0
ruby "tests/smoke.rb" "$provider"
shasum -a 256 "$base" > "$base.verified.sha256"
