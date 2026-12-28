#!/usr/bin/env bash
set -euo pipefail
version=${1:?Specify a PHP version}
grep -Fxq -- "$version" /etc/homestead/php-versions || exit 2
for tool in php php-config phpize; do
    test -x "/usr/bin/$tool$version"
done
for tool in php php-config phpize; do
    update-alternatives --set "$tool" "/usr/bin/$tool$version"
done
