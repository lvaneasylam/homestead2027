#!/usr/bin/env bash
set -euo pipefail
packages=()
while read -r v; do packages+=("php$v-xhprof"); done < /etc/homestead/php-versions
apt-get install -y "${packages[@]}"
