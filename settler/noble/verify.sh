#!/usr/bin/env bash
set -euo pipefail
[[ /etc/localtime -ef /usr/share/zoneinfo/Asia/Shanghai && $(date +%z) == +0800 ]]
[[ $(cat /etc/timezone) == Asia/Shanghai ]]
[[ $(php -r 'echo PHP_MAJOR_VERSION,".",PHP_MINOR_VERSION;') == 8.6 ]]
php -r 'exit(version_compare(PHP_VERSION,"8.6.1","<") ? 1 : 0);'
probe=$(mktemp /var/www/html/hs-XXXXXXXX.php)
trap 'rm -f "$probe"' EXIT
cat > "$probe" <<'PHP'
<?php
if (date_default_timezone_get() !== 'Asia/Shanghai' || date('P') !== '+08:00') {
    die('Unexpected PHP timezone: '.date_default_timezone_get());
}
if (!date_default_timezone_set('PRC') || date('P') !== '+08:00') {
    die('Missing PRC timezone compatibility');
}
if (PHP_VERSION_ID < 70200 && !extension_loaded('mcrypt')) { die('Missing mcrypt'); }
if (PHP_VERSION_ID < 70400 && (!extension_loaded('recode') || recode_string('UTF-8..ISO-8859-1', 'ok') !== 'ok')) { die('Missing recode'); }
if (ini_get('upload_max_filesize') !== '256M' || ini_get('post_max_size') !== '280M') { die('Incorrect PHP limits'); }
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
for unit in nginx redis-server memcached supervisor cron; do systemctl is-active --quiet "$unit"; done
redis-cli ping | grep -Fx PONG
if command -v mailpit || command -v mailhog; then exit 1; fi
sudo -Hu vagrant env PATH="/usr/local/lib/homestead/7.1:$PATH" composer --version | grep -F '2.2.34'
sudo -Hu vagrant env PATH="/usr/local/lib/homestead/8.6:$PATH" composer --version | grep -F '2.11.4'
mirror cn --dry-run
for tool in node npm yarn pnpm composer; do "$tool" --version; done
dpkg-query -W > /etc/homestead/packages.tsv
