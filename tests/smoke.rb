require 'fileutils'
require 'yaml'

root = File.expand_path('..', __dir__)
provider = ARGV.fetch(0, 'parallels')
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
  sites = versions.map { |v| {'map'=>"php#{v.delete('.')}.test", 'to'=>'/home/vagrant/code/public', 'php'=>v} }
  settings = {'name'=>"hs2027-smoke-#{provider.tr('_','-')}-#{Process.pid}", 'provider'=>provider,
              'memory'=>4096, 'cpus'=>2, 'ip'=>'192.168.56.58', 'sites'=>sites,
              'folders'=>[{'map'=>'./example', 'to'=>'/home/vagrant/code'}],
              'databases'=>['homestead'], 'variables'=>[{'key'=>'HOMESTEAD_CHECK','value'=>'first'}]}
  if extras
    settings['features'] = {'go'=>true}
    File.write('example/public/admin.php', '<?php echo "admin:", getenv("HOMESTEAD_CHECK");')
    File.write('example/public/router.php', '<?php echo $_GET["s"], ":", $_GET["page"];')
    sites.last.merge!('type'=>'thinkphp', 'index'=>'admin.php', 'routephp'=>'router.php')
  end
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
              'mysql homestead -e "SELECT 1"',
              'test "$(mysql -Nse "SELECT @@bind_address")" = 127.0.0.1',
              %q{test "$(sudo mysql --no-defaults -Nse "SELECT plugin FROM mysql.user WHERE user='root' AND host='localhost'")" = auth_socket},
              "test \"$(systemctl list-units --type=service --state=running --no-legend 'php*-fpm.service' | wc -l)\" -eq #{sites.size}"]
    sites.each do |site|
      domain = site.fetch('map')
      curl = "curl -fsS --resolve #{domain}:443:127.0.0.1 https://#{domain}"
      if site['routephp']
        checks << 'go version; for tool in gcc g++ make pkg-config; do command -v "$tool"; done'
        checks << "test \"$(#{curl}/)\" = 'admin:#{value}'"
        checks << "test \"$(#{curl}/orders/list?page=2)\" = '/orders/list:2'"
      else
        checks << "test \"$(#{curl}/)\" = '#{site.fetch('php')}:#{value}'"
      end
    end
    command('ssh', '-c', checks.join("\n"))
    puts "HTTPS + FPM + database: #{sites.size} sites passed (#{value})"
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
