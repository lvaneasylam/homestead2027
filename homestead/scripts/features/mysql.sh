#!/usr/bin/env bash
set -euo pipefail

# Old mysqlnd clients reject the MySQL 8.0 greeting before account selection.
# Configure only a new or Homestead-owned development instance on loopback.
marker=/etc/homestead/database
if [[ -f $marker && $(cat "$marker") != mysql ]] ||
   [[ ! -f $marker && ( -d /var/lib/mysql/mysql || -x /usr/sbin/mysqld ) ]]; then
    echo 'Refusing to reconfigure an existing SQL engine. Use a fresh VM.' >&2
    exit 1
fi
candidate=$(LC_ALL=C apt-cache policy mysql-server | awk '/Candidate:/ {print $2}')
if [[ $candidate != 8.0.* ]]; then
    echo "Legacy PHP requires Ubuntu MySQL 8.0; found: $candidate" >&2
    exit 1
fi
conf=/etc/mysql/mysql.conf.d/zz-homestead-legacy.cnf
settings='[mysqld]
bind-address = 127.0.0.1
default_authentication_plugin = mysql_native_password'
if [[ ! -f $conf || $(cat "$conf") != "$settings" ]]; then
    install -d "${conf%/*}"
    printf '%s\n' "$settings" > "$conf"
    if systemctl is-active --quiet mysql; then
        systemctl restart mysql
    fi
fi
exec /usr/local/sbin/homestead-database mysql
