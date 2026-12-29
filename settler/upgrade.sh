#!/usr/bin/env bash
# Only run against a disposable, full clone of a verified local base image.
set -euo pipefail
cd "$(dirname "$0")/.."
arch=${1:?Expected architecture}
version=${2:?Expected new version}
[[ $arch == arm64 || $arch == amd64 ]] || exit 2
[[ $version =~ ^15\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ && $version != 15.0.[01] ]] || exit 2
input="builds/homestead-15.0.1-$arch-parallels.box"
output="$PWD/builds/homestead-$version-$arch-parallels.box"
[[ ! -e $output && ! -L $output && -s $input && -s $input.verified.sha256 ]] || exit 1
read -r checksum filename < "$input.verified.sha256"
[[ $filename == "$input" && $checksum =~ ^[0-9a-f]{64}$ ]] || exit 1
# Never let environment overrides redirect a build to an existing machine.
unset VAGRANT_CWD VAGRANT_DOTFILE_PATH VAGRANT_VAGRANTFILE
work=$(mktemp -d "$PWD/builds/upgrade-XXXXXXXX")
echo "Isolated upgrade: $work"
cp "settler/Upgrade.Vagrantfile" "$work/Vagrantfile"
printf '%s\n' "$arch" "$checksum" > "$work/source.txt"
cd "$work"
vagrant validate
state=$(vagrant status --machine-readable)
grep -q ',default,state,not_created$' <<< "$state" || { echo 'Refusing to reuse a VM.' >&2; exit 1; }
vagrant up --provider parallels --no-provision
vagrant provision
# The final step restored the public bootstrap key; do not reconnect via SSH.
for ((i=0; i<30; i++)); do
    state=$(vagrant status --machine-readable)
    if grep -q ',default,state,stopped$' <<< "$state"; then
        vagrant package --output "$output"
        exit 0
    fi
    sleep 3
done
echo 'Upgrade VM did not stop; refusing to package.' >&2
exit 1
