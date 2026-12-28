#!/usr/bin/env bash
set -euo pipefail
# Each PHP ABI needs its own build. Never copy a binary across ABI directories.
version=${php:-$(php -r 'echo PHP_MAJOR_VERSION,".",PHP_MINOR_VERSION;')}
grep -Fxq -- "$version" /etc/homestead/php-versions || exit 2
if "php$version" --ri trader >/dev/null 2>&1; then exit 0; fi
work=$(mktemp -d)
cd "$work"
curl -fsSL https://pecl.php.net/get/trader -o trader.tgz
tar -xzf trader.tgz --strip-components=1
"phpize$version"
./configure --with-php-config="/usr/bin/php-config$version"
make -j2
make install
echo 'extension=trader.so' > "/etc/php/$version/mods-available/trader.ini"
phpenmod -v "$version" trader
"php$version" --ri trader
