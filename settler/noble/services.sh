#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get install -y apache2 libapache2-mod-fcgid
systemctl disable --now apache2
a2enmod rewrite ssl proxy proxy_fcgi headers actions alias
a2dissite 000-default
sed -i 's/www-data/vagrant/g' /etc/apache2/envvars
apt-get install -y nginx redis-server memcached beanstalkd imagemagick \
    postgresql-16 postgresql-16-postgis-3 postgresql-server-dev-16
sed -i 's/^user www-data;/user vagrant;/' /etc/nginx/nginx.conf
install -d -o vagrant -g vagrant /home/vagrant/.config /home/vagrant/.config/nginx
install -o vagrant -g vagrant -m 0644 /dev/null /home/vagrant/.config/nginx/nginx.conf
cat > /etc/nginx/conf.d/homestead.conf <<'CONF'
server_names_hash_bucket_size 128;
client_max_body_size 280M;
include /home/vagrant/.config/nginx/nginx.conf;
CONF
systemctl enable --now nginx redis-server memcached beanstalkd supervisor cron
systemctl restart nginx
systemctl start postgresql@16-main
if [[ $(sudo -u postgres psql -Atc "SELECT 1 FROM pg_roles WHERE rolname='homestead'") != 1 ]]; then
    sudo -u postgres psql -v ON_ERROR_STOP=1 -c "CREATE ROLE homestead LOGIN CREATEDB PASSWORD 'secret'"
fi
if [[ $(sudo -u postgres psql -Atc "SELECT 1 FROM pg_database WHERE datname='homestead'") != 1 ]]; then
    sudo -u postgres createdb -O homestead homestead
fi
systemctl disable --now postgresql
systemctl stop postgresql@16-main
# Select the local SQL engine at provision time. Never erase or convert data.
install -m 0755 database.sh /usr/local/sbin/homestead-database
cd /home/vagrant
source ./fetch.sh
cache=/var/cache/homestead
install -d "$cache"
fetch "$cache/composer.phar" 564e8ef1c09f08d3e3244b652e61379ee5153a8ea014debce0490ac9f81ec8de \
    https://getcomposer.org/download/2.11.4/composer.phar https://github.com/composer/composer/releases/download/2.11.4/composer.phar
install -m 0755 "$cache/composer.phar" /usr/local/bin/composer
install -m 0755 hs-mirror.py /usr/local/bin/mirror
# Seed build defaults without caching the future owner's provision policy.
sudo -Hu vagrant python3 - <<'PYTHON'
from pathlib import Path
import runpy, platform
mirror = runpy.run_path('/usr/local/bin/mirror')
for tool in ('composer','pip','npm','node','go'):
    mirror['apply_files'](mirror['pending'](Path.home(),'arm64' if platform.machine() == 'aarch64' else 'amd64',tool,'cn'))
PYTHON
composer_packages() {
    sudo -Hu vagrant composer global require --no-interaction --no-plugins --no-scripts laravel/installer:^5 laravel/envoy:^2
}
if ! composer_packages; then
    echo 'Retrying public build packages on upstream Packagist' >&2
    sudo -Hu vagrant composer config --global --unset repos.packagist
    composer_packages
fi
grep -Fq '/.config/composer/vendor/bin' /home/vagrant/.profile || printf '\nexport PATH="$HOME/.config/composer/vendor/bin:$HOME/.composer/vendor/bin:$PATH"\n' >> /home/vagrant/.profile
arch=$(dpkg --print-architecture)
case $arch in
    arm64) node_arch=arm64; digest=1d72b6c0f94bed300f455af7a57c373b1b899cf6768c51176b336a200db5de31 ;;
    amd64) node_arch=x64; digest=e18f625c59096773a08eabc889e41a9b44a265478ca3ad36441b66f8216dde17 ;;
    *) exit 2 ;;
esac
file="v24.24.0/node-v24.24.0-linux-$node_arch.tar.xz"
fetch "$cache/node.tar.xz" "$digest" "https://npmmirror.com/mirrors/node/$file" "https://nodejs.org/dist/$file"
tar -xJf "$cache/node.tar.xz" -C /usr/local --strip-components=1
npm install -g pnpm@10 yarn@1 --registry=https://registry.npmmirror.com --no-fund --no-audit --ignore-scripts ||
    npm install -g pnpm@10 yarn@1 --registry=https://registry.npmjs.org --no-fund --no-audit --ignore-scripts
# Reuse the pinned archive; no .nvmrc lookup or second binary download.
node_dir=/home/vagrant/.nvm/versions/node/v24.24.0
sudo -Hu vagrant mkdir -p "$node_dir"
sudo -Hu vagrant tar -xJf "$cache/node.tar.xz" -C "$node_dir" --strip-components=1
bash configure-runtimes.sh 8.6 24
install -m 0644 /usr/local/bin/composer22 "$cache/composer22.phar"
