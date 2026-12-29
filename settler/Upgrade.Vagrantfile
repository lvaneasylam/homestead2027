require 'uri'
root = File.expand_path('../..', __dir__)
name = File.basename(__dir__)
abort 'Not an isolated build directory' unless name.match?(/\Aupgrade-[a-zA-Z0-9]{8}\z/)
arch, digest = File.readlines(File.join(__dir__, 'source.txt'), chomp: true)
abort 'Invalid build input' unless %w[arm64 amd64].include?(arch) && digest.match?(/\A[a-f0-9]{64}\z/)
source = File.join(root, 'builds', "homestead-15.0.1-#{arch}-parallels.box")
Vagrant.configure('2') do |config|
  # A unique local import avoids reusing an unrelated box registered under the same version.
  config.vm.box = "local/#{name}"
  config.vm.box_url = "file://#{URI::DEFAULT_PARSER.escape(source, /[^a-zA-Z0-9_.~\/-]/)}"
  config.vm.box_download_checksum_type = 'sha256'
  config.vm.box_download_checksum = digest
  config.vm.box_check_update = false
  config.vm.synced_folder '.', '/vagrant', disabled: true
  config.ssh.forward_agent = false
  config.vm.provider 'parallels' do |p|
    p.name = "hs2027-#{name}"
    p.linked_clone = false
  end
  %w[homestead/scripts/php-versions homestead/scripts/php-select.sh homestead/scripts/php-fpm.sh
     homestead/scripts/hs-mirror.py homestead/scripts/configure-runtimes.sh homestead/scripts/timezone.sh
     homestead/resources/aliases settler/noble/php.sh settler/noble/php-packages settler/noble/database.sh
     settler/noble/verify.sh settler/noble/seal.sh].each do |file|
    config.vm.provision 'file', source: File.join(root, file), destination: "/home/vagrant/#{File.basename(file)}"
  end
  config.vm.provision 'shell', inline: <<~'SH'
    set -eu
    cd /home/vagrant
    test ! -e /vagrant/Homestead.yaml
    test ! -e /home/vagrant/code
    cmp php-versions /etc/homestead/php-versions
    install -m 0755 hs-mirror.py /usr/local/bin/mirror
    install -m 0755 database.sh /usr/local/sbin/homestead-database
    bash php.sh
    bash timezone.sh
    bash configure-runtimes.sh 8.6 24
    bash verify.sh
    bash seal.sh
    systemd-run --on-active=10s /usr/sbin/poweroff
  SH
end
