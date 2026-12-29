#!/usr/bin/env bash
set -euo pipefail
zone=Asia/Shanghai
zones=/usr/share/zoneinfo
test -r "$zones/$zone"
test -s /etc/homestead/php-versions

if [[ $(readlink /etc/localtime || true) != "$zones/$zone" ]]; then
    timedatectl set-timezone "$zone"
fi
printf '%s\n' "$zone" > /etc/timezone

# Noble may omit the legacy name still requested by ThinkPHP applications.
if [[ ! -e "$zones/PRC" ]]; then
    ln -s "$zone" "$zones/PRC"
fi

# Load after 99-homestead.ini, which set UTC in earlier 2027 boxes.
while read -r version; do
    for sapi in cli fpm; do
        printf 'date.timezone = %s\n' "$zone" > "/etc/php/$version/$sapi/conf.d/zz-homestead-timezone.ini"
    done
done < /etc/homestead/php-versions
