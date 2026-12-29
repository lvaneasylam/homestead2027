require 'fileutils'
require 'yaml'

root = File.expand_path('..', __dir__)
provider = ARGV.fetch(0, 'parallels')
version = ENV.fetch('HS_SMOKE_VERSION', '15.0.1')
abort 'Unknown Box version' unless version.match?(/\A15\.\d+\.\d+\z/)
abort 'Unknown provider' unless %w[parallels virtualbox vmware_desktop].include?(provider)
extras = ARGV.include?('--extras')
prepare = ARGV.include?('--prepare')
abort 'Unknown smoke option' unless (ARGV.drop(1) - %w[--prepare --extras]).empty?
versions = File.readlines(File.join(root, 'homestead/scripts/php-versions')).map(&:strip)
prefix = prepare ? 'validate' : 'integration'
work = File.join(root, 'builds', "#{prefix}-#{provider}-#{Process.pid}")
abort "Already exists: #{work}. Do not overwrite an existing machine." if File.exist?(work)
FileUtils.mkdir_p(work)
Dir.chdir(work) do
  puts "Isolated test: #{work}" unless prepare
  FileUtils.cp_r(File.join(root, 'homestead/scripts'), '.')
  FileUtils.cp(File.join(root, 'homestead/Vagrantfile'), '.')
  FileUtils.cp(File.join(root, 'homestead/resources/aliases'), '.')
  FileUtils.mkdir_p('example/public')
  File.write('example/public/index.php', <<~'PHP')
    <?php
    header('Content-Type: text/plain');
    echo PHP_MAJOR_VERSION, '.', PHP_MINOR_VERSION, ':', getenv('HOMESTEAD_CHECK');
  PHP
  File.write('example/public/timezone.php', <<~'PHP')
    <?php
    echo PHP_SAPI, ':', date_default_timezone_get(), ':', date('P');
    if (date_default_timezone_set('PRC') && date('P') === '+08:00') {
        echo ':PRC';
    }
  PHP
  sites = versions.map do |v|
    project = "php#{v.delete('.')}"
    FileUtils.mkdir_p("example/#{project}")
    FileUtils.cp_r('example/public', "example/#{project}/public")
    {'map'=>"#{project}.test", 'to'=>"/home/vagrant/code/#{project}/public", 'php'=>v}
  end
  settings = {'name'=>"hs2027-smoke-#{provider.tr('_','-')}-#{Process.pid}", 'provider'=>provider, 'version'=>version,
              'memory'=>4096, 'cpus'=>2, 'default_ports'=>false, 'ip'=>'192.168.56.58', 'sites'=>sites,
              'folders'=>[{'map'=>'./example', 'to'=>'/home/vagrant/code'}],
              'databases'=>['homestead'], 'variables'=>[{'key'=>'HOMESTEAD_CHECK','value'=>'first'}]}
  if extras
    settings['features'] = {'go'=>true, 'ohmyzsh'=>true}
    sites.find { |site| site['php'] == '7.1' }['node'] = '18.13.0'
    File.write('example/php86/public/admin.php', '<?php echo "admin:", getenv("HOMESTEAD_CHECK");')
    File.write('example/php86/public/router.php', '<?php echo $_GET["s"], ":", $_GET["page"];')
    sites.last.merge!('type'=>'thinkphp', 'port'=>85, 'index'=>'admin.php', 'routephp'=>'router.php')
  end
  File.write('example/check-runtime.sh', <<~'SH')
    set -e
    cd /home/vagrant/code/php71/public
    php-config --version | grep -F "$1."
    php -r 'echo PHP_MAJOR_VERSION,".",PHP_MINOR_VERSION,PHP_EOL;' | grep -Fx "$1"
    node --version | grep -F "v$2."
    if [ "$1" = 7.1 ]; then composer --version | grep -F 2.2.34; fi
    cd /home/vagrant/code/php86
    php-config --version | grep -F '8.6.'
    node --version | grep -F 'v24.'
    composer --version | grep -F 2.11.4
    php56
    composer --version | grep -F 2.2.34
    php86
    composer --version | grep -F 2.11.4
  SH
  File.write('Homestead.yaml', YAML.dump(settings))
  if prepare
    puts work
    exit
  end
  def command(*args)
    puts "Testing: vagrant #{args.first}"
    system('vagrant', *args) || abort("Vagrant failed: #{args.first}")
  end
  def verify(sites, value)
    checks = ['set -eu', 'sudo nginx -t', 'test "$(php -r \'echo PHP_MAJOR_VERSION,".",PHP_MINOR_VERSION;\')" = 8.6',
              'test "$(timedatectl show -p Timezone --value)" = Asia/Shanghai',
              'test "$(cat /etc/timezone)" = Asia/Shanghai',
              'test "$(env -u TZ date +%z)" = +0800',
              'while read -r v; do test "$("php$v" /home/vagrant/code/public/timezone.php)" = cli:Asia/Shanghai:+08:00:PRC; done < /etc/homestead/php-versions',
              'mysql homestead -e "SELECT 1"',
              'test "$(mysql -Nse "SELECT @@bind_address")" = 127.0.0.1',
              %q{test "$(sudo mysql --no-defaults -Nse "SELECT plugin FROM mysql.user WHERE user='root' AND host='localhost'")" = auth_socket},
              "test \"$(systemctl list-units --type=service --state=running --no-legend 'php*-fpm.service' | wc -l)\" -eq #{sites.size}"]
    sites.each do |site|
      domain = site.fetch('map')
      curl = "curl -fsS --resolve #{domain}:443:127.0.0.1 https://#{domain}"
      curl = "curl -fsS --resolve #{domain}:80:127.0.0.1 http://#{domain}" if site['routephp']
      checks << "test \"$(#{curl}/timezone.php)\" = fpm-fcgi:Asia/Shanghai:+08:00:PRC"
      if site['routephp']
        checks << 'go version; for tool in gcc g++ make pkg-config; do command -v "$tool"; done'
        checks << "test \"$(#{curl}/)\" = 'admin:#{value}'"
        checks << "test \"$(#{curl}/orders/list?page=2)\" = '//orders/list:2'"
        checks << %Q{test "$(curl -fsS --resolve #{domain}:85:127.0.0.1 http://#{domain}:85/)" = 'admin:#{value}'}
      else
        checks << "test \"$(#{curl}/)\" = '#{site.fetch('php')}:#{value}'"
      end
    end
    command('ssh', '-c', checks.join("\n"))
    legacy = sites.find { |s| s['php'] == '7.1' }
    args = legacy ? "7.1 #{legacy.fetch('node', '24').split('.').first}" : '8.6 24'
    shells = sites.last['routephp'] ? %w[bash zsh] : %w[bash]
    shells.each { |shell| command('ssh', '-c', "#{shell} -ic '. /home/vagrant/code/check-runtime.sh #{args}'") }
    puts "Web + FPM + CLI + database: #{sites.size} sites passed (#{value})"
  end
  command('up', '--provider', provider)
  verify(sites, 'first')
  settings['sites'] = [sites.last]
  settings['variables'].first['value'] = 'second'
  File.write('Homestead.yaml', YAML.dump(settings))
  command('reload', '--provision')
  verify(settings['sites'], 'second')
  command('reload')
  verify(settings['sites'], 'second')
  command('halt')
  puts "PASS: #{provider}; retained VM in #{work}"
end
