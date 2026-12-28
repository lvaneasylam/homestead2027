#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
engine=${1:?Expected mysql or mariadb}
case $engine in
    mysql) other=mariadb ;;
    mariadb) other=mysql ;;
    *) exit 2 ;;
esac
marker=/etc/homestead/database
if [[ -f $marker && $(cat "$marker") != "$engine" ]] || \
   [[ -d /var/lib/mysql/mysql && ! -f $marker ]] || \
   dpkg-query -W -f='${db:Status-Status}' "$other-server" 2>/dev/null | grep -Fxq installed; then
    echo 'Refusing to replace an existing SQL engine or unmanaged database. Use a fresh VM.' >&2
    exit 1
fi
printf '%s\n' "$engine" > "$marker"
apt-get install --no-remove -y "$engine-server" "$engine-client"
systemctl enable --now "$engine"
mysql --no-defaults --protocol=socket -uroot -e "SELECT VERSION()"
if [[ $engine == mysql ]]; then
    auth="WITH mysql_native_password BY 'secret'"
else
    auth="BY 'secret'"
fi
# Only local development accounts need the legacy protocol. Keep root on its socket.
mysql --no-defaults --protocol=socket -uroot <<SQL
CREATE USER IF NOT EXISTS 'homestead'@'localhost' IDENTIFIED $auth;
CREATE USER IF NOT EXISTS 'homestead'@'127.0.0.1' IDENTIFIED $auth;
GRANT ALL PRIVILEGES ON *.* TO 'homestead'@'localhost';
GRANT ALL PRIVILEGES ON *.* TO 'homestead'@'127.0.0.1';
SQL
install -o vagrant -g vagrant -m 0600 /dev/null /home/vagrant/.my.cnf
printf '[client]\nuser=homestead\npassword=secret\nhost=127.0.0.1\n' > /home/vagrant/.my.cnf
for v in $(cat /etc/homestead/php-versions); do
    "php$v" -r '$db = new PDO("mysql:host=127.0.0.1", "homestead", "secret"); exit($db->query("SELECT 1")->fetchColumn() == 1 ? 0 : 1);'
done
