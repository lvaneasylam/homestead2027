#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p "builds"
ruby "tests/runtime.rb"
bash "tests/fpm.sh"
python3 "tests/check.py"
for script in homestead/scripts/*.sh homestead/scripts/{features,site-types}/*.sh homestead/resources/{,localized/}aliases settler/{*.sh,noble/*.sh,packer/bento/*.sh} tests/*.sh; do
    bash -n "$script"
done
for file in homestead/{Vagrantfile,resources/localized/Vagrantfile,scripts/{homestead,ssh-ports,macos-ports}.rb} settler/{metadata.rb,Upgrade.Vagrantfile} tests/smoke.rb; do ruby -c "$file"; done
if [[ ${1:-} == --packer ]]; then
    for provider in parallels virtualbox vmware; do
        for arch in arm64 amd64; do
            printf '%s %s: ' "$provider" "$arch"
            bash "settler/build.sh" validate "$provider" "$arch"
        done
    done
fi
