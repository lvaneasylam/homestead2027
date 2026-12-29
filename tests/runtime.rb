require "json"
require 'minitest/autorun'
require 'ostruct'
require 'open3'
require 'yaml'
require_relative '../homestead/scripts/homestead'

module Vagrant
  def self.has_plugin?(_name); false; end
  module Util
    module Platform
      def self.windows?; false; end
    end
  end
end

class Machine < OpenStruct
  def define(name); self.name = name; end
  def network(*args); end
  def synced_folder(*args); end
  def provider(name); end
  def provision(name, opts = {})
    item = OpenStruct.new(opts.merge(name: name))
    yield item if block_given?
    self.steps << item
  end
end

class RuntimeTest < Minitest::Test
  def configure(options = {})
    vm = Machine.new(steps: [])
    Homestead.configure(OpenStruct.new(vm: vm, ssh: OpenStruct.new), options)
    vm
  end

  def test_defaults
    vm = configure('sites' => [{'map'=>'project.test', 'to'=>'/srv/project'}])
    assert_equal 'local/homestead2027', vm.box
    assert_equal '8.6', vm.steps.find { |s| s.name == 'Creating Site: project.test' }.args[4]
    assert_equal ['8.6'], vm.steps.find { |s| s.name == 'Manage PHP-FPM' }.args
  end

  def test_loopback_forwarding
    port = {'host'=>33060,'guest'=>3306}
    assert_equal({33060=>3306}, HomesteadSSHPorts.mappings([port]))
    assert_raises(ArgumentError) { HomesteadSSHPorts.mappings([port, port]) }
    assert_raises(ArgumentError) { HomesteadSSHPorts.mappings([port.merge('protocol'=>'udp')]) }
    [0, 65536, nil, '1:22', '-p', '007'].each do |bad|
      assert_raises(ArgumentError) { HomesteadSSHPorts.mappings([port.merge('guest'=>bad)]) }
    end
    assert_raises(ArgumentError) { configure('port_transport'=>'invalid') }
    settings = {'port_transport'=>'ssh', 'ports'=>[{'send'=>8081, 'to'=>80}]}
    HomesteadSSHPorts.stub(:configure, lambda { |_config, entries|
      assert_equal({8081=>80, 44300=>443}, HomesteadSSHPorts.mappings(entries))
    }) { configure(settings) }
  end

  def test_macos_loopback_plan
    settings = {'port_transport'=>'ssh', 'ip'=>'192.168.56.57', 'ports'=>[
      {'host'=>85, 'guest'=>85, 'via'=>'launchd'}, {'send'=>33060, 'to'=>3306},
      {'send'=>80, 'to'=>85, 'via'=>'launchd'}
    ]}
    assert_empty HomesteadMacPorts.plan({})
    assert_empty HomesteadMacPorts.plan('ports'=>[settings['ports'][1]])
    plan = HomesteadMacPorts.plan(settings)
    assert_equal({ip: '192.168.56.57', ports: [80, 85], guest: 85}, plan)
    xml = HomesteadMacPorts.plist(**plan)
    assert_includes xml, '<key>UserName</key><string>nobody</string>'
    assert_includes xml, '<key>ProgramArguments</key><array><string>/usr/bin/nc</string>'
    assert_includes xml, '<string>192.168.56.57</string><string>85</string></array>'
    assert_equal [['127.0.0.1','80'],['::1','80'],['127.0.0.1','85'],['::1','85']],
      xml.scan(%r{<key>SockNodeName</key><string>([^<]+)</string><key>SockServiceName</key><integer>(\d+)</integer>})
  end

  def test_invalid_macos_forwarding
    entry = {'send'=>80, 'to'=>85, 'via'=>'launchd'}
    settings = {'port_transport'=>'ssh', 'ip'=>'192.168.56.57', 'ports'=>[entry]}
    %w[autonetwork 127.0.0.1 192.0.2.1 ::1].each do |ip|
      assert_raises(ArgumentError) { HomesteadMacPorts.plan(settings.merge('ip'=>ip)) }
    end
    assert_raises(ArgumentError) { HomesteadMacPorts.plan(settings.merge('port_transport'=>'nat')) }
    [[entry.merge('protocol'=>'udp')], [entry.merge('send'=>1024)], [entry, entry],
     [entry, entry.merge('send'=>85, 'to'=>86)]].each do |ports|
      assert_raises(ArgumentError) { HomesteadMacPorts.plan(settings.merge('ports'=>ports)) }
    end
    assert_raises(ArgumentError) { configure('ports'=>[entry.merge('via'=>'unknown')]) }
    error = assert_raises(ArgumentError) do
      configure(settings.merge('ports'=>[entry, {'send'=>80, 'to'=>8080}]))
    end
    assert_match(/Duplicate host port 80/, error.message)
  end

  def test_runtime_policy
    vm = configure('php'=>'7.4','node'=>'20','sites'=>[{'map'=>'a.test','to'=>'/srv/proj/public','type'=>'thinkphp','port'=>85,'node'=>'18'}])
    site = vm.steps.find { |s| s.name == 'Creating Site: a.test' }
    assert_equal '7.4', site.args[4]
    assert_equal 'index.html index.htm index.php', site.args[11]
    assert_equal '80', site.env['HS_EXTRA_PORT']
    assert_equal 'off', site.env['HS_TLS']
    refute vm.steps.any? { |s| s.name == 'Creating Certificate: a.test' }
    runtime = vm.steps.find { |s| s.name == 'Configure project runtimes' }
    assert_includes runtime.args, '18'
    assert_includes runtime.args, '20'
    assert_raises(ArgumentError) { configure('node'=>'foo;') }
    assert_raises(ArgumentError) { configure('php_settings'=>{'memory_limit'=>'1M;bad'}) }
    assert_raises(ArgumentError) { configure('php_settings'=>{'post_max_size'=>'10M'}) }
    assert_raises(ArgumentError) { configure('sites'=>[{'map'=>'a.test','listen80'=>false}]) }
    assert_includes render_site('type'=>'static'), 'index index.html index.htm;'
    refute_includes render_site('type'=>'thinkphp'), 'ssl_certificate'
    assert_includes render_site('type'=>'thinkphp','port'=>85), 'listen 80;'
    refute_includes render_site('type'=>'thinkphp','port'=>85,'listen80'=>false), 'listen 80;'
    assert_includes render_site('type'=>'thinkphp','ssl'=>8443), 'listen 8443 ssl'
  end

  def test_load_balancer_uses_only_an_existing_certificate
    sites = [{'map'=>'plain.test', 'type'=>'thinkphp', 'to'=>'/srv/plain'}]
    balancers = lambda do
      configure('load_balancer'=>true, 'sites'=>sites).steps.select { |s| s.path.to_s.end_with?('/install-load-balancer.sh') }.map(&:args)
    end
    assert_equal [[]], balancers.call
    sites.unshift({'map'=>'secure.test', 'to'=>'/srv/secure'})
    assert_equal [['secure.test']], balancers.call
  end

  def test_timezone_before_fpm
    steps = configure.steps
    timezone = steps.index { |s| s.path == File.expand_path('homestead/scripts/timezone.sh') }
    refute_nil timezone
    assert_operator timezone, :<, steps.index { |s| s.name == 'Manage PHP-FPM' }
  end

  def test_mirror_policy_and_install_order
    settings = YAML.load("mirror: cn\nmirrors: {apt: auto, pip: tuna, npm: official, ohmyzsh: gitee}\n")
    steps = configure(settings).steps
    install = steps.find { |s| s.name == 'Configure mirrors' }
    refute_nil install
    assert_includes install.inline, '/usr/local/bin/mirror'
    assert_operator steps.index(install), :<, steps.index { |s| s.name == 'apt_update' }
    assert_equal %w[apt=auto composer=cn pip=tuna npm=official node=cn go=cn], install.args
    defaults = configure.steps.find { |s| s.name == 'Configure mirrors' }
    assert_equal %w[apt=auto composer=auto pip=auto npm=auto node=auto go=auto], defaults.args
    assert_raises(ArgumentError) { configure('mirror'=>'tuna') }
    [false, {'other'=>'auto'}, {'npm'=>'tuna'}, {'ohmyzsh'=>'official'}, {'apt'=>nil}].each do |invalid|
      assert_raises(ArgumentError) { configure('mirrors'=>invalid) }
    end
  end

  # Render the server block only: no root access or writes to /etc on the host.
  def render_site(options)
    site = {'map'=>'entry.test', 'to'=>'/srv/app'}.merge(options)
    step = configure('sites'=>[site]).steps.find { |s| s.name == 'Creating Site: entry.test' }
    script = File.read(step.path)
    body = script[(script.index("tls_listen=''") || script.index('block="server {'))...script.index('echo "$block"')]
    output, error, status = Open3.capture3(step.env || {}, 'bash', '-c', body + 'printf "%s" "$block"', 'test', *step.args.map(&:to_s))
    assert status.success?, error
    output
  end

  def test_custom_entry_templates
    Homestead::PHP_ENTRIES.each do |type|
      default = render_site('type'=>type)
      assert_includes default, %w[thinkphp fastadmin].include?(type) ? 'index index.html index.htm index.php;' : 'index index.php;'
      custom = render_site('type'=>type, 'index'=>'admin.php')
      assert_includes custom, 'index admin.php;'
      assert_includes custom, '/admin.php'
      refute_includes custom, '/index.php'
    end
    %w[thinkphp fastadmin thinkphp5 thinkphp6 thinkphp8].each do |type|
      output = render_site('type'=>type, 'index'=>'admin.php', 'routephp'=>'api/router.php')
      assert_includes output, 'index admin.php;'
      pattern = type == 'fastadmin' ? '^/(.*)$' : '^(.*)$'
      assert_includes output, "rewrite #{pattern} /api/router.php?s=/$1 last;"
    end
    output = render_site('type'=>'php', 'index'=>['home.html','admin.php'])
    assert_includes output, 'index home.html admin.php;'
    assert_includes output, 'try_files $uri $uri/ /admin.php?$query_string;'
    output = render_site('index'=>'index.html index.htm index.php', 'routephp'=>'api.php')
    assert_includes output, 'index index.html index.htm index.php;'
    assert_includes output, 'try_files $uri $uri/ /api.php?$query_string;'
    assert_includes render_site('index'=>'', 'routephp'=>nil), 'index index.php;'
    assert_includes render_site('type'=>'static'), 'try_files $uri $uri/ =404;'
    assert_includes render_site('type'=>'vue', 'index'=>'app.html'), 'try_files $uri $uri/ /app.html;'
  end

  def test_shorthand_and_feature_switches
    vm = configure(YAML.load(<<~YAML))
      features: {GO: true, mysql: false}
      sites:
        www.test: /srv/app
        admin.test: {type: ThinkPHP, to: /srv/app, php: "7.4", index: admin.php}
        go.test: {type: go, to: 8080}
        web.test: {type: react, to: /srv/web}
    YAML
    sites = vm.steps.select { |s| s.name.start_with?('Creating Site:') }
    assert_equal %w[laravel.sh thinkphp.sh proxy.sh spa.sh], sites.map { |s| File.basename(s.path) }
    assert_equal %w[index.php index.php], sites[0].args.last(2)
    assert_equal %w[admin.php admin.php], sites[1].args.last(2)
    assert_equal '8080', sites[2].args[1]
    assert_equal %w[8.6 7.4], vm.steps.find { |s| s.name == 'Manage PHP-FPM' }.args
    assert_equal 1, vm.steps.count { |s| s.name == 'Installing golang' }
    refute vm.steps.any? { |s| s.name == 'Installing mysql' }
    vm = configure('features'=>[{'go'=>false}], 'sites'=>{'api.test'=>{'type'=>'golang','to'=>8080}})
    refute vm.steps.any? { |s| s.name == 'Installing golang' }
    assert_empty vm.steps.find { |s| s.name == 'Manage PHP-FPM' }.args
    assert_raises(ArgumentError) { configure('features'=>[{'go'=>true},{'golang'=>false}]) }
    assert_raises(ArgumentError) { configure('features'=>{'go'=>'false'}) }
  end

  def test_reject_invalid_entries
    [{'type'=>'bad'}, {'index'=>'../admin.php'}, {'index'=>"a.php\nother.php"},
     {'routephp'=>'router.php;'}, {'routephp'=>'app.html'}, {'index'=>'/foo.php'},
     {'type'=>'spa','index'=>'x.php'}, {'type'=>'static','routephp'=>'y.php'},
     {'type'=>'go','to'=>80}, {'type'=>'go','to'=>65536}, {'type'=>'proxy','index'=>'index.php'},
     {'type'=>'frontcontroller','index'=>'foo.php','routephp'=>'bar.php'}].each do |bad|
      assert_raises(ArgumentError, bad.inspect) { configure('sites'=>{'bad.test'=>bad}) }
    end
  end

  def test_legacy_and_deduplication
    sites = [5.6, '7.4', '7.4'].each_with_index.map { |v,i| {'map'=>"site#{i}.test",'to'=>'/srv/app','php'=>v} }
    vm = configure('php'=>'8.4', 'sites'=>sites, 'features'=>[{'php8.5'=>true},{'php7.4'=>false}])
    assert_equal %w[5.6 7.4 8.5], vm.steps.find { |s| s.name == 'Manage PHP-FPM' }.args
    assert_equal ['8.4'], vm.steps.find { |s| s.name == 'Changing PHP CLI Version' }.args
    refute vm.steps.any? { |s| s.path.to_s.include?('/features/php') }
  end

  def test_invalid_versions
    ['8.7','8.6; exit','7',nil].each do |v|
      assert_raises(ArgumentError) { configure('sites'=>[{'php'=>v}]) }
    end
  end

  def test_ambiguous_databases
    assert_raises(ArgumentError) { configure('features'=>[{'mysql'=>true},{'mariadb'=>true}]) }
  end

  def test_templates
    sample = File.read('homestead/resources/Homestead.yaml')
    assert_equal sample, File.read('homestead/Homestead.yaml.example')
    options = Dir['homestead/scripts/features/*.sh'].map { |p| File.basename(p, '.sh') }.reject { |name| name.start_with?('php') }
    assert_empty options.reject { |name| sample.include?("- #{name}:") }
    [YAML.load_file('homestead/resources/Homestead.yaml'),JSON.parse(File.read('homestead/resources/Homestead.json'))].each do |cfg|
      vm = configure(cfg)
      assert_equal 'homestead2027', vm.name
      assert_equal '15.0.1', vm.box_version
      vm.steps.each { |step| assert File.file?(step.path),step.path if step.path }
    end
  end
  def test_all_php_and_site_types
    versions = Homestead::PHP_VERSIONS
    sites = Dir['homestead/scripts/site-types/*.sh'].sort.each_with_index.map do |path, i|
      {'map'=>"test#{i}.test", 'type'=>File.basename(path, '.sh'), 'php'=>versions[i % versions.length], 'to'=>'/srv/app'}
    end
    vm = configure('sites'=>sites, 'variables'=>[{'key'=>'APP_ENV','value'=>'local'}])
    assert_equal versions, vm.steps.find { |s| s.name == 'Manage PHP-FPM' }.args
    assert_equal 23, vm.steps.count { |s| s.name.start_with?('Creating Site:') }
    data = vm.steps.find { |s| s.name == 'Configure PHP environment' }
    assert_equal 'local', JSON.parse(Base64.strict_decode64(data.env.fetch('HOMESTEAD_VARS'))).first['value']
    assert data.sensitive
  end

  def test_feature_paths_and_dependencies
    Dir['homestead/scripts/features/*.sh'].each do |path|
      name = File.basename(path, '.sh')
      next if name.start_with?('php')
      vm = configure('features'=>[{name=>true}])
      assert vm.steps.any? { |s| s.path == File.expand_path(path) }, name
    end
    vm = configure('features'=>[{'timescaledb'=>true},{'mysql'=>false}], 'databases'=>['app'])
    assert vm.steps.any? { |s| s.name == 'Creating Postgres Database: app' }
    refute vm.steps.any? { |s| s.name.include?('MySQL') }
    assert_raises(ArgumentError) { configure('features'=>[{'../other'=>true}]) }
    assert_raises(ArgumentError) { configure('features'=>[{'dockstead'=>true},{'docker'=>false}]) }
  end
  def test_refuse_old_box
    assert_raises(ArgumentError) { configure('box'=>'laravel/homestead') }
  end
end
