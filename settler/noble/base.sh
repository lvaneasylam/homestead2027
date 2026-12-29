#!/usr/bin/env bash
set -euo pipefail
source /etc/os-release
[[ $ID == ubuntu && $VERSION_ID == 24.04 && $(uname -r) == 6.8.* ]]
[[ $(dpkg --print-architecture) == "${TARGET_ARCH:?}" ]]
cloud-init status --wait
# A retry within this build already has the verified index and installed PHP.
if [[ -s /etc/homestead/php-versions && -x /usr/bin/php8.6 && -s /etc/apt/sources.list.d/php.sources ]]; then
    echo 'Resuming provision after PHP installation'
    exit 0
fi
export NEEDRESTART_MODE=a
export DEBIAN_FRONTEND=noninteractive
# Subiquity can restore upstream URLs even after selecting a mirror.
sources=/etc/apt/sources.list.d/ubuntu.sources
mapfile -t mirrors < <(python3 - "$TARGET_ARCH" <<'PY'
from contextlib import redirect_stdout
import runpy, shutil, sys
mirror = runpy.run_path('/home/vagrant/hs-mirror.py')
options = mirror['sources'](sys.argv[1])['apt']
with redirect_stdout(sys.stderr):
    first = mirror['benchmark']('apt', options) if shutil.which('curl') else None
for name in dict.fromkeys([first, 'cn', 'tuna', 'official']):
    if name:
        print(options[name][0])
PY
)
updated=false
for url in "${mirrors[@]}"; do
    sed -i "s|^URIs:.*|URIs: $url|" "$sources"
    if apt-get -o Acquire::Retries=2 -o Acquire::https::Timeout=25 update --error-on=any; then updated=true; break; fi
    echo "Ubuntu mirror unavailable: $url; trying next mirror" >&2
done
[[ $updated == true ]]
python3 /home/vagrant/cache.py restore
apt-get install -y --no-install-recommends ca-certificates curl gnupg lsb-release \
    build-essential dkms linux-headers-generic "linux-headers-$(uname -r)" bzip2 perl git unzip zip jq \
    netcat-openbsd xz-utils dos2unix cron rsync nfs-common cifs-utils python3 \
    sqlite3 libfcgi-bin supervisor htop ripgrep acl wget ufw bash-completion
install -d -m 0755 /etc/homestead /etc/apt/keyrings
curl -fsSL --connect-timeout 10 --max-time 45 --retry 4 --retry-all-errors https://packages.sury.org/debsuryorg-archive-keyring.deb -o /etc/homestead/keyring.deb
echo '7511384559c9ddf1d5ce5f60be429ae9d4e7d01d9480d6f1b7a30c0810cf8b60  /etc/homestead/keyring.deb' | sha256sum -c -
dpkg -i /etc/homestead/keyring.deb
cat > /etc/apt/sources.list.d/php.sources <<'SOURCES'
Types: deb
URIs: https://packages.sury.org/php/
Suites: noble
Components: main
Signed-By: /usr/share/keyrings/debsuryorg-archive-keyring.gpg
SOURCES
for attempt in 1 2 3; do
    if apt-get -o Acquire::Retries=4 update --error-on=any; then
        python3 /home/vagrant/cache.py restore
        exit 0
    fi
    sleep 5
done
exit 1
