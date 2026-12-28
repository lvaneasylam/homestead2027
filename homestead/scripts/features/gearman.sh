#!/usr/bin/env bash
set -euo pipefail
packages=()
while read -r v; do packages+=("php$v-gearman"); done < /etc/homestead/php-versions
apt-get install -y gearman-job-server "${packages[@]}"
systemctl enable --now gearman-job-server
