#!/usr/bin/env bash
# Exercise service selection without touching the host's service manager.
set -euo pipefail
versions="$PWD/homestead/scripts/php-versions"
function systemctl() { printf '%s\n' "$*"; }
function check_fpm() { :; }
function run() {
    { declare -f systemctl check_fpm; sed -e "s|^versions=.*|versions=\"$versions\"|" -e 's/"php-fpm$v" -t/check_fpm/' -e 's|test -S .*|:|' "homestead/scripts/php-fpm.sh"; } | bash -s -- "$@"
}
log=$(run 5.6 8.6)
test $(echo "$log" | grep -c '^enable ') -eq 2
test $(echo "$log" | grep -c '^disable --now ') -eq 11
[[ $log == *'restart php8.6-fpm'* ]]
[[ $log == *'restart php5.6-fpm'* ]]
log=$(run)
test $(echo "$log" | grep -c '^disable --now ') -eq 13
if (run 8.7); then exit 1; fi
echo 'FPM selection OK'
