#!/usr/bin/env bash
set -euo pipefail
[[ $(php -r 'echo PHP_MAJOR_VERSION,".",PHP_MINOR_VERSION;') == 8.6 ]]
php -r 'exit(version_compare(PHP_VERSION,"8.6.1","<") ? 1 : 0);'
probe=$(mktemp /var/www/html/hs-XXXXXXXX.php)
trap 'rm -f "$probe"' EXIT
cat > "$probe" <<'PHP'
<?php
foreach (explode(' ', 'pdo_mysql pdo_pgsql pdo_sqlite mbstring curl gd intl bcmath xml zip redis imagick memcached soap apcu igbinary msgpack') as $ext) {
    if (!extension_loaded($ext)) { die('Missing extension: '.$ext); }
}
echo 'verified:', PHP_MAJOR_VERSION, '.', PHP_MINOR_VERSION;
PHP
chmod 0644 "$probe"
mapfile -t versions < /etc/homestead/php-versions
for v in "${versions[@]}"; do
    [[ $("php$v" "$probe") == "verified:$v" ]]
    module_dir=$("php-config$v" --extension-dir)
    "php$v" -d "zend_extension=$module_dir/xdebug.so" -r 'exit(extension_loaded("xdebug") ? 0 : 1);'
    "php${v/./}"
    [[ $(php -r 'echo PHP_MAJOR_VERSION,".",PHP_MINOR_VERSION;') == "$v" ]]
    [[ $(php-config --version) == "$v."* ]]
    [[ /usr/bin/phpize -ef /usr/bin/phpize$v ]]
    "php-fpm$v" -t
    systemctl start "php$v-fpm"
    result=$(SCRIPT_FILENAME="$probe" REQUEST_METHOD=GET cgi-fcgi -bind -connect "/run/php/php$v-fpm.sock")
    [[ $result == *"verified:$v" ]] || { echo "$result" >&2; exit 1; }
    systemctl disable --now "php$v-fpm"
    echo "CLI + FPM $v OK"
done
php86
nginx -t
apache2ctl configtest
for unit in nginx redis-server memcached supervisor cron mailpit; do systemctl is-active --quiet "$unit"; done
redis-cli ping | grep -Fx PONG
curl -fsS --retry 5 --retry-connrefused http://127.0.0.1:8025/ -o /dev/null
for tool in node npm yarn pnpm composer; do "$tool" --version; done
dpkg-query -W > /etc/homestead/packages.tsv
