#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
install -m 0644 php-versions /etc/homestead/php-versions
install -m 0755 php-select.sh /usr/local/sbin/homestead-php
install -m 0755 php-fpm.sh /usr/local/sbin/homestead-fpm
install -o vagrant -g vagrant -m 0644 aliases /home/vagrant/.bash_aliases
install -d -o vagrant -g vagrant /home/vagrant/.homestead-features
install -m 0600 /dev/null /etc/homestead/environment
chown vagrant:vagrant /etc/homestead/environment
grep -Fxq '. /etc/homestead/environment' /home/vagrant/.profile || printf '\n. /etc/homestead/environment\n' >> /home/vagrant/.profile
mapfile -t versions < php-versions
read -ra modules < php-packages
packages=()
for v in "${versions[@]}"; do
    packages+=("${modules[@]/#/php$v-}")
    case $v in 5.6|7.0|7.1) packages+=("php$v-mcrypt") ;; esac
    case $v in 5.6|7.[0-3]) packages+=("php$v-recode") ;; esac
done
# Resolve shared dependencies and run package triggers only once.
if [[ $(dpkg-query -W -f='${db:Status-Status}\n' "${packages[@]}" 2>/dev/null | grep -c '^installed$') != "${#packages[@]}" ]]; then
    apt-get -o Acquire::Retries=3 -o Acquire::https::Timeout=30 install --no-remove --no-install-recommends -y "${packages[@]}"
fi
for v in "${versions[@]}"; do
    systemctl disable --now "php$v-fpm"
    for sapi in cli fpm; do
        cat > "/etc/php/$v/$sapi/conf.d/99-homestead.ini" <<'INI'
error_reporting = E_ALL
display_errors = On
memory_limit = 512M
opcache.revalidate_freq = 0
cgi.fix_pathinfo = 0
upload_max_filesize = 256M
post_max_size = 280M
INI
    done
    # Xdebug is opt-in, including for legacy SAPIs.
    phpdismod -v "$v" xdebug
    sed -i -E 's/^user = .*/user = vagrant/;s/^group = .*/group = vagrant/;s/^listen.owner = .*/listen.owner = vagrant/;s/^listen.group = .*/listen.group = vagrant/;s/^;?listen.mode = .*/listen.mode = 0660/;s/^pm = .*/pm = ondemand/' "/etc/php/$v/fpm/pool.d/www.conf"
    printf '#!/bin/sh\nexec sudo /usr/local/sbin/homestead-php %s\n' "$v" > "/usr/local/bin/php${v/./}"
    chmod 0755 "/usr/local/bin/php${v/./}"
    touch "/home/vagrant/.homestead-features/php${v/./}"
done
/usr/local/sbin/homestead-php "${versions[-1]}"
