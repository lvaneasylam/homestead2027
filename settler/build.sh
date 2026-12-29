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
version=${4:-15.0.1}
[[ $# -le 4 && $version =~ ^15\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || { echo 'Expected a 15.x.y version' >&2; exit 2; }
case $provider in parallels|vmware|virtualbox) ;; *) exit 2 ;; esac
case $arch in arm64|amd64) ;; *) exit 2 ;; esac
args=(-var "provider=$provider" -var "arch=$arch" -var "box_version=$version" settler/packer)
case $action in
    init) mkdir -p "$PACKER_PLUGIN_PATH"; "$packer" init "settler/packer" ;;
    # Validate the full template without colliding with a retained build VM.
    validate) "$packer" validate -var 'validation_only=true' "${args[@]}" ;;
    build|full|cached|upgrade)
        [[ $native == "$arch" ]] || { echo "Build $arch on a native $arch host" >&2; exit 2; }
        base="builds/homestead-$version-$arch-$provider"
        for path in "$base" "$base.box" "$base.box.json" "$base.box.verified.sha256" "$base.cache.tar"; do
            [[ ! -e $path && ! -L $path ]] || { echo "Output exists: $path" >&2; exit 1; }
        done
        if [[ $action == upgrade ]]; then
            [[ $provider == parallels && $version != 15.0.1 && $version != 15.0.0 ]] || { echo 'Use parallels and a new version above 15.0.1' >&2; exit 2; }
            bash "settler/upgrade.sh" "$arch" "$version"
            test -s "$base.box"
            ruby "settler/metadata.rb" "$base.box" "$provider" "$arch"
            exit 0
        fi
        mkdir -p "builds/cache"
        if [[ $action == cached ]]; then args=(-var 'use_cache=true' "${args[@]}"); fi
        if [[ $provider == parallels && $arch == arm64 && ! -e builds/ubuntu-24.04.5-live-server-arm64.autoinstall.iso ]]; then
            python3 "settler/packer/parallels_arm64.py"
        fi
        "$packer" validate "${args[@]}"
        "$packer" build "${args[@]}"
        test -s "$base.box"
        test -s "$base.cache.tar"
        mv "$base.cache.tar" "builds/cache/noble-$arch.tar"
        ruby "settler/metadata.rb" "$base.box" "$provider" "$arch"
        ;;
    *) echo 'Usage: bash settler/build.sh init|validate|full|cached|upgrade|build [parallels|virtualbox|vmware] [arm64|amd64] [15.x.y]' >&2; exit 2 ;;
esac
