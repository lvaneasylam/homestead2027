#!/usr/bin/env bash
set -euo pipefail
install -d -o vagrant -g vagrant -m 0700 /home/vagrant/.ssh
curl -fsSL --connect-timeout 10 --max-time 20 --retry 2 --retry-all-errors https://raw.githubusercontent.com/hashicorp/vagrant/main/keys/vagrant.pub -o /tmp/vagrant.pub ||
    curl -fsSL --connect-timeout 10 --max-time 20 --retry 3 https://cdn.jsdelivr.net/gh/hashicorp/vagrant@main/keys/vagrant.pub -o /tmp/vagrant.pub
echo '55009a554ba2d409565018498f1ad5946854bf90fa8d13fd3fdc2faa102c1122  /tmp/vagrant.pub' | sha256sum -c -
install -o vagrant -g vagrant -m 0600 /tmp/vagrant.pub /home/vagrant/.ssh/authorized_keys
printf 'PasswordAuthentication no\nUseDNS no\n' > /etc/ssh/sshd_config.d/00-homestead.conf
sshd -t
cd /home/vagrant
rm -f base.sh configure-runtimes.sh hs-mirror.py php.sh php-versions php-packages php-select.sh php-fpm.sh aliases database.sh services.sh verify.sh seal.sh
rm -f cache.py cache-in.tar cache-out.tar fetch.sh timezone.sh
rm -f /var/cache/homestead/{node.tar.xz,composer.phar,composer22.phar}
apt-get clean
# Generate instance-specific keys before sshd validates its configuration.
install -d /etc/systemd/system/ssh.service.d
cat > /etc/systemd/system/ssh.service.d/hostkeys.conf <<'UNIT'
[Service]
ExecStartPre=
ExecStartPre=/usr/bin/ssh-keygen -A
ExecStartPre=/usr/sbin/sshd -t
UNIT
rm -f /etc/ssh/ssh_host_*key* /var/lib/systemd/random-seed
printf 'network: {config: disabled}\n' > /etc/cloud/cloud.cfg.d/99-homestead.cfg
truncate -s 0 /etc/machine-id
