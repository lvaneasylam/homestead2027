#!/usr/bin/env bash
set -euo pipefail
versions=/etc/homestead/php-versions
for v in "$@"; do
    grep -Fxq -- "$v" "$versions" || exit 2
    "php-fpm$v" -t
done
while read -r v <&3; do
    service="php$v-fpm"
    if [[ " $* " == *" $v "* ]]; then
        systemctl enable "$service"
        systemctl restart "$service"
        systemctl is-active --quiet "$service"
        test -S "/run/php/php$v-fpm.sock"
    else
        systemctl disable --now "$service"
    fi
done 3< "$versions"
