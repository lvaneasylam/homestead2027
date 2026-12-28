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
client_max_body_size 110M;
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
curl -fsSL --retry 4 --retry-all-errors https://github.com/composer/composer/releases/download/2.11.4/composer.phar -o /tmp/composer.phar
echo '564e8ef1c09f08d3e3244b652e61379ee5153a8ea014debce0490ac9f81ec8de  /tmp/composer.phar' | sha256sum -c -
install -m 0755 /tmp/composer.phar /usr/local/bin/composer
cd /home/vagrant
sudo -Hu vagrant composer global require --no-interaction --no-plugins --no-scripts laravel/installer:^5 laravel/envoy:^2
grep -Fq '/.config/composer/vendor/bin' /home/vagrant/.profile || printf '\nexport PATH="$HOME/.config/composer/vendor/bin:$HOME/.composer/vendor/bin:$PATH"\n' >> /home/vagrant/.profile
arch=$(dpkg --print-architecture)
case $arch in
    arm64) node_arch=arm64; digest=1d72b6c0f94bed300f455af7a57c373b1b899cf6768c51176b336a200db5de31 ;;
    amd64) node_arch=x64; digest=e18f625c59096773a08eabc889e41a9b44a265478ca3ad36441b66f8216dde17 ;;
    *) exit 2 ;;
esac
curl -fsSL --retry 4 --retry-all-errors "https://nodejs.org/dist/v24.24.0/node-v24.24.0-linux-$node_arch.tar.xz" -o /tmp/node.tar.xz
printf '%s  /tmp/node.tar.xz\n' "$digest" | sha256sum -c -
tar -xJf /tmp/node.tar.xz -C /usr/local --strip-components=1
npm install -g pnpm@10 yarn@1 --no-fund --no-audit --ignore-scripts
case $arch in
    amd64) digest=f4c0d62fcb32faa9747037990dc7667a255224055c9ed482511448fd85e94e20 ;;
    arm64) digest=50d1fbf5d9bb63c0eb283ec6061ae3bbe22ad37ec18115687303355514730874 ;;
    *) exit 2 ;;
esac
curl -fsSL --retry 4 --retry-all-errors "https://github.com/axllent/mailpit/releases/download/v1.35.1/mailpit-linux-$arch.tar.gz" -o /tmp/mailpit.tar.gz
printf '%s  /tmp/mailpit.tar.gz\n' "$digest" | sha256sum -c -
tar -xzf /tmp/mailpit.tar.gz -C /usr/local/bin mailpit
cat > /etc/systemd/system/mailpit.service <<'UNIT'
[Unit]
Description=Homestead Mailpit
After=network.target
[Service]
User=vagrant
ExecStart=/usr/local/bin/mailpit --smtp 127.0.0.1:1025 --listen 127.0.0.1:8025
Restart=on-failure
[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable --now mailpit
echo 'postfix postfix/mailname string homestead.test' | debconf-set-selections
echo 'postfix postfix/main_mailer_type select Local only' | debconf-set-selections
apt-get install -y postfix
postconf -e 'relayhost = [127.0.0.1]:1025' 'inet_interfaces = loopback-only' 'default_transport = smtp'
systemctl restart postfix
