#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PACKER_PLUGIN_PATH="$PWD/builds/tools/plugins" CHECKPOINT_DISABLE=1
packer="$PWD/builds/tools/packer"
if [[ ! -x "$packer" ]]; then packer=packer; fi
case $(uname -m) in
    arm64|aarch64) native=arm64 ;;
    x86_64|amd64) native=amd64 ;;
    *) echo 'Unsupported CPU architecture' >&2; exit 2 ;;
esac
action=${1:-validate}
provider=${2:-parallels}
arch=${3:-$native}
case $provider in parallels|vmware|virtualbox) ;; *) exit 2 ;; esac
case $arch in arm64|amd64) ;; *) exit 2 ;; esac
args=(-var "provider=$provider" -var "arch=$arch" settler/packer)
case $action in
    init) mkdir -p "$PACKER_PLUGIN_PATH"; "$packer" init "settler/packer" ;;
    # Validate the full template without colliding with a retained build VM.
    validate) "$packer" validate -var 'validation_only=true' "${args[@]}" ;;
    build)
        [[ $native == "$arch" ]] || { echo "Build $arch on a native $arch host" >&2; exit 2; }
        base="builds/homestead-15.0.0-$arch-$provider"
        [[ ! -e "$base.box" && ! -e "$base" ]] || { echo "Output exists: $base" >&2; exit 1; }
        "$packer" validate "${args[@]}"
        "$packer" build "${args[@]}"
        test -s "$base.box"
        ruby "settler/metadata.rb" "$base.box" "$provider" "$arch"
        ;;
    *) echo 'Usage: bash settler/build.sh init|validate|build [parallels|virtualbox|vmware] [arm64|amd64]' >&2; exit 2 ;;
esac
