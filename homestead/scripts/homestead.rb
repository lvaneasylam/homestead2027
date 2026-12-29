require 'base64'
require 'json'
require_relative 'ssh-ports'
require_relative 'macos-ports'

# Main Homestead Class
class Homestead
  PHP_VERSIONS = File.readlines(File.join(__dir__, 'php-versions')).map(&:strip).freeze
  DEFAULT_PHP = PHP_VERSIONS.last
  SITE_ALIASES = {
    'apigility'=>'zf', 'expressive'=>'zf', 'symfony'=>'symfony2',
    'php'=>'laravel', 'thinkphp5'=>'thinkphp', 'thinkphp6'=>'thinkphp', 'thinkphp8'=>'thinkphp',
    'go'=>'proxy', 'golang'=>'proxy', 'vue'=>'spa', 'react'=>'spa'
  }.freeze
  PHP_ENTRIES = %w[laravel thinkphp fastadmin yii symfony4 frontcontroller].freeze
  ENTRY_FILE = %r{\A(?:[a-zA-Z0-9_-]+/)*[a-zA-Z0-9_-][a-zA-Z0-9_.-]*\.(?:php|html?)\z}

  # Arguments 12 and 13 retain the original index / routephp interface.
  def self.site_entries(site, type)
    html = %w[spa static].include?(type)
    unless PHP_ENTRIES.include?(type) || html
      raise ArgumentError, "#{type} does not support index or routephp" if site['index'] || site['routephp']
      return ['', '']
    end
    raw = site['index']
    files = raw.is_a?(String) ? raw.split(/ +/).reject(&:empty?) : Array(raw)
    if files.empty?
      files = case type
              when 'thinkphp', 'fastadmin' then %w[index.html index.htm index.php]
              when 'static' then %w[index.html index.htm]
              when 'spa' then ['index.html']
              else ['index.php']
              end
    end
    unless files.all? { |f| f.is_a?(String) && ENTRY_FILE.match?(f) }
      raise ArgumentError, "Invalid index for #{site['map']}"
    end
    if html
      raise ArgumentError, "#{type} requires HTML entries only" if site['routephp'] || files.any? { |f| f.end_with?('.php') }
      return [files.join(' '), type == 'static' ? '=404' : "/#{files.first}"]
    end
    route = site['routephp']
    route = files.find { |f| f.end_with?('.php') } || 'index.php' if route.nil? || route == ''
    unless route.is_a?(String) && ENTRY_FILE.match?(route) && route.end_with?('.php')
      raise ArgumentError, "Invalid routephp for #{site['map']}"
    end
    if type == 'frontcontroller' && files != [route]
      raise ArgumentError, 'frontcontroller requires a single matching PHP entry'
    end
    [files.join(' '), route]
  end

  def self.site_script(type)
    File.join(__dir__, 'site-types', "#{type == 'static' ? 'spa' : type}.sh")
  end

  def self.php_version(value)
    version = value.to_s
    raise ArgumentError, "Unsupported PHP version: #{value.inspect}" unless PHP_VERSIONS.include?(version)
    version
  end

  def self.mirror_policy(settings)
    default = settings.fetch('mirror', 'auto')
    modes = %w[auto cn official]
    raise ArgumentError, 'mirror must be auto, cn or official' unless modes.include?(default)

    overrides = settings.fetch('mirrors', {})
    tools = %w[apt composer pip npm node go]
    unless overrides.is_a?(Hash) && (overrides.keys - tools - ['ohmyzsh']).empty?
      raise ArgumentError, 'mirrors must be a map of supported tools'
    end
    raise ArgumentError, 'ohmyzsh requires gitee' unless overrides.fetch('ohmyzsh', 'gitee') == 'gitee'

    tools.map do |tool|
      mode = overrides.fetch(tool, default)
      unless modes.include?(mode) || (mode == 'tuna' && %w[apt pip].include?(tool))
        raise ArgumentError, "Invalid mirrors.#{tool} mode"
      end
      "#{tool}=#{mode}"
    end
  end

  def self.node_version(value)
    raise ArgumentError, 'Use a Node major or exact version, e.g. 24 or 18.13.0' unless value.to_s.match?(/\A(?:1[4-9]|[2-9][0-9])(?:\.\d+\.\d+)?\z/)
    value.to_s
  end

  def self.php_limits(settings)
    defaults = {'memory_limit'=>'512M', 'upload_max_filesize'=>'256M', 'post_max_size'=>'280M'}
    options = settings.fetch('php_settings', {})
    unless options.is_a?(Hash) && (options.keys - defaults.keys).empty? && options.values.all? { |v| v.to_s.match?(/\A[1-9]\d{0,5}M\z/) }
      raise ArgumentError, 'php_settings requires memory_limit, upload_max_filesize or post_max_size in M'
    end
    limits = defaults.merge(options)
    raise ArgumentError, 'post_max_size must exceed upload_max_filesize' unless limits['post_max_size'].to_i > limits['upload_max_filesize'].to_i
    limits
  end

  def self.configure(config, settings)
    mirrors = mirror_policy(settings)
    sites = settings['sites'] ||= []
    if sites.is_a?(Hash)
      sites = settings['sites'] = sites.map do |domain, options|
        options = {'to'=>options} if options.is_a?(String)
        raise ArgumentError, "Invalid site options for #{domain}" unless options.is_a?(Hash) && !options.key?('map')
        options.merge('map'=>domain)
      end
    end
    features = settings['features'] ||= []
    features = settings['features'] = features.map { |key, value| {key=>value} } if features.is_a?(Hash)
    features.each do |feature|
      if feature.is_a?(Hash) && feature.size == 1 && %w[go golang].include?(feature.keys.first.to_s.downcase)
        feature.replace('golang'=>feature.values.first)
      end
      unless feature.is_a?(Hash) && feature.size == 1 && feature.keys.first.to_s.match?(/\A[a-z0-9][a-z0-9.-]*\z/)
        raise ArgumentError, "Invalid Homestead feature name"
      end
      value = feature.values.first
      unless value == true || value == false || value.is_a?(Hash)
        raise ArgumentError, "#{feature.keys.first} requires true, false or an options map"
      end
    end
    if features.select { |f| f.key?('golang') }.uniq.size > 1
      raise ArgumentError, 'Conflicting Go settings; use a single golang entry'
    end
    features.uniq! { |feature| feature.keys.first }
    enabled = features.reject { |feature| feature.values.first == false }.flat_map(&:keys)
    if enabled.include?('mysql') && enabled.include?('mariadb')
      raise ArgumentError, 'Choose either mysql or mariadb, not both'
    end
    if !enabled.include?('mariadb') && !features.any? { |f| f.key?('mysql') }
      features.unshift({'mysql' => true})
    end
    {'dockstead' => 'docker', 'timescaledb' => 'postgresql'}.each do |feature, dependency|
      next unless enabled.include?(feature)
      entry = features.find { |f| f.key?(dependency) }
      raise ArgumentError, "#{feature} requires #{dependency}" if entry && entry[dependency] == false
      features.delete(entry) if entry
      features.unshift(entry || {dependency => true})
    end
    enabled = features.reject { |feature| feature.values.first == false }.flat_map(&:keys)
    cli = php_version(settings.fetch('php', DEFAULT_PHP))
    node = node_version(settings.fetch('node', '24'))
    limits = php_limits(settings)
    projects = {}
    versions = []
    sites.each do |site|
      version = php_version(site.fetch('php', cli))
      raise ArgumentError, 'Invalid site domain' unless site['map'].to_s.match?(/\A[a-zA-Z0-9_][a-zA-Z0-9._-]*\z/)
      type = site.fetch('type', 'laravel').to_s.downcase
      if %w[go golang].include?(type)
        port = site['to'].to_s
        web_ports = [site.fetch('port', 80), site.fetch('ssl', 443)].map(&:to_s)
        unless port.match?(/\A[1-9][0-9]{0,4}\z/) && port.to_i <= 65535 && !web_ports.include?(port)
          raise ArgumentError, 'Go sites require a local backend port in to, different from the web ports'
        end
      end
      type = site['type'] = SITE_ALIASES.fetch(type, type)
      unless type.match?(/\A[a-z0-9_-]+\z/) && File.file?(site_script(type))
        raise ArgumentError, "Unknown site type: #{type}"
      end
      site['to'] = site['to'].to_s if type == 'proxy' && site['to'].is_a?(Integer)
      site_node = node_version(site.fetch('node', node))
      if !%w[proxy apache-proxy].include?(type) && site['to'].to_s.start_with?('/')
        root = File.expand_path(site['to']).sub(%r{/(public|dist|web|webroot)\z}, '')
        pair = [version, site_node]
        if projects.key?(root) && projects[root] != pair
          warn "Conflicting runtimes for #{root}; using global CLI defaults there" if projects[root]
          projects[root] = nil
        else
          projects[root] = pair
        end
      end
      if site.key?('php') || !%w[proxy apache-proxy spa static].include?(type)
        site['php'] = version
        versions << version
      end
    end
    enabled.grep(/\Aphp[0-9]/).each { |name| versions << php_version(name[3..-1]) }
    projects.compact!

    # Only new, dedicated Homestead 2027 machines can use these provisioners.
    if settings['box'] == 'laravel/homestead'
      raise ArgumentError, 'Set box to local/homestead2027 and version to 15.0.1 in a separate directory'
    end
    # Set The VM Provider
    ENV['VAGRANT_DEFAULT_PROVIDER'] = settings['provider'] ||= 'virtualbox'

    # Configure Local Variable To Access Scripts From Remote Location
    script_dir = File.dirname(__FILE__)

    # Only forward the SSH agent when explicitly requested.
    config.ssh.forward_agent = settings.fetch('forward_agent', false)

    # Configure Verify Host Key
    if settings.has_key?('verify_host_key')
      config.ssh.verify_host_key = settings['verify_host_key']
    end

    # Configure The Box
    config.vm.define settings['name'] ||= 'homestead2027'
    config.vm.box = settings['box'] ||= 'local/homestead2027'
    config.vm.box_check_update = false if settings['box'] == 'local/homestead2027'
    unless settings.has_key?('SpeakFriendAndEnter')
      config.vm.box_version = settings['version'] ||= '15.0.1'
    end
    config.vm.hostname = settings['hostname'] ||= 'homestead2027'

    # Configure A Private Network IP
    if settings['ip'] != 'autonetwork'
      config.vm.network :private_network, ip: settings['ip'] ||= '192.168.56.57'
    else
      config.vm.network :private_network, ip: '0.0.0.0', auto_network: true
    end

    # Configure Additional Networks
    if settings.has_key?('networks')
      settings['networks'].each do |network|
        config.vm.network network['type'], ip: network['ip'], mac: network['mac'], bridge: network['bridge'] ||= nil, dev: network['dev'] ||= nil, netmask: network['netmask'] ||= '255.255.255.0'
      end
    end

    # Configure A Few VirtualBox Settings
    config.vm.provider 'virtualbox' do |vb|
      vb.name = settings['name'] ||= 'homestead2027'
      vb.customize ['modifyvm', :id, '--memory', settings['memory'] ||= '2048']
      vb.customize ['modifyvm', :id, '--cpus', settings['cpus'] ||= '1']
      vb.customize ['modifyvm', :id, '--natdnsproxy1', 'on']
      vb.customize ['modifyvm', :id, '--natdnshostresolver1', settings['natdnshostresolver'] ||= 'on']

      if settings.has_key?('gui') && settings['gui']
        vb.gui = true
      end
      # --paravirtprovider none|default|legacy|minimal|hyperv|kvm
      # Specifies which paravirtualization interface to provide to
      # the guest operating system.
      if settings.has_key?('paravirtprovider') && settings['paravirtprovider']
        vb.customize ['modifyvm', :id, '--paravirtprovider', settings['paravirtprovider'] ||= 'kvm']
      end

      if Vagrant::Util::Platform.windows?
        vb.customize ["setextradata", :id, "VBoxInternal2/SharedFoldersEnableSymlinksCreate/v-root", "1"]
      end
    end

    # Override Default SSH port on the host
    if settings.has_key?('default_ssh_port')
      config.vm.network :forwarded_port, guest: 22, host: settings['default_ssh_port'], auto_correct: false, id: "ssh"
    end

    # Configure A Few VMware Settings
    ['vmware_fusion', 'vmware_workstation', 'vmware_desktop'].each do |vmware|
      config.vm.provider vmware do |v|
        v.vmx['displayName'] = settings['name'] ||= 'homestead2027'
        v.vmx['memsize'] = settings['memory'] ||= 2048
        v.vmx['numvcpus'] = settings['cpus'] ||= 1
        if settings.has_key?('gui') && settings['gui']
          v.gui = true
        end
      end
    end

    # Configure A Few Hyper-V Settings
    config.vm.provider "hyperv" do |h, override|
      h.vmname = settings['name'] ||= 'homestead2027'
      h.cpus = settings['cpus'] ||= 1
      h.memory = settings['memory'] ||= 2048
      h.linked_clone = true
      if settings.has_key?('hyperv_mac') && settings['hyperv_mac']
        h.mac = settings['hyperv_mac']
      end
      if settings.has_key?('hyperv_maxmemory') && settings['hyperv_maxmemory']
        h.maxmemory = settings['hyperv_maxmemory']
      end
      if settings.has_key?('hyperv_enable_virtualization_extensions') && settings['hyperv_enable_virtualization_extensions']
        h.enable_virtualization_extensions = true
      end

      if Vagrant.has_plugin?('vagrant-hostmanager')
        override.hostmanager.ignore_private_ip = true
      end
    end

    # Configure A Few Parallels Settings
    config.vm.provider 'parallels' do |v|
      v.name = settings['name'] ||= 'homestead2027'
      v.update_guest_tools = settings['update_parallels_tools'] ||= false
      v.memory = settings['memory'] ||= 2048
      v.cpus = settings['cpus'] ||= 1
    end

    # Configure libvirt settings
    config.vm.provider "libvirt" do |libvirt|
      libvirt.default_prefix = ''
      libvirt.memory = settings["memory"] ||= "2048"
      libvirt.cpus = settings["cpus"] ||= "1"
      libvirt.nested = "true"
      libvirt.disk_bus = "virtio"
      libvirt.machine_type = "q35"
      libvirt.disk_driver :cache => "none"
      libvirt.memorybacking :access, :mode => 'shared'
      libvirt.nic_model_type = "virtio"
      libvirt.driver = "kvm"
      libvirt.qemu_use_session = false
    end

    # Standardize Ports Naming Schema
    if settings.has_key?('ports')
      settings['ports'].each do |port|
        port['guest'] ||= port['to']
        port['host'] ||= port['send']
        port['protocol'] ||= 'tcp'
      end
    else
      settings['ports'] = []
    end

    # Default Port Forwarding
    default_ports = {
      80 => 8000,
      443 => 44300,
    }

    transport = settings.fetch('port_transport', 'nat')
    raise ArgumentError, 'port_transport must be nat or ssh' unless %w[nat ssh].include?(transport)
    forwards = settings['ports'].dup
    # Use Default Port Forwarding Unless Overridden
    unless settings.has_key?('default_ports') && settings['default_ports'] == false
      default_ports.each do |guest, host|
        unless settings['ports'].any? { |mapping| mapping['guest'] == guest }
          forwards << {'guest'=>guest, 'host'=>host, 'host_ip'=>'127.0.0.1'}
        end
      end
    end

    forwards.each do |port|
      raise ArgumentError, 'via must be launchd or omitted' if port.key?('via') && port['via'] != 'launchd'
    end
    unless HomesteadMacPorts.plan(settings).empty?
      HomesteadSSHPorts.mappings(forwards) # Check conflicts across both transports.
      raise ArgumentError, 'launchd requires macOS' unless RUBY_PLATFORM.include?('darwin')
      forwards.reject! { |port| port['via'] == 'launchd' }
      config.trigger.after :up, :resume, :reload do |trigger|
        trigger.ruby { |_env, _machine| HomesteadMacPorts.manage('start', settings) }
      end
      config.trigger.after :halt, :suspend, :destroy do |trigger|
        trigger.ruby { |_env, _machine| HomesteadMacPorts.manage('stop', settings) }
      end
    end
    if transport == 'ssh'
      HomesteadSSHPorts.configure(config, forwards)
    else
      forwards.each do |port|
        options = {guest: port['guest'], host: port['host'], protocol: port.fetch('protocol', 'tcp'), auto_correct: true}
        options[:host_ip] = port['host_ip'] if port['host_ip']
        config.vm.network 'forwarded_port', **options
      end
    end

    # Check the guest before any user data is copied.
    config.vm.provision 'Check Homestead Box', type: 'shell' do |s|
      s.inline = 'test -f /etc/homestead/php-versions || { echo "Requires Homestead 2027 Box 15" >&2; exit 1; }'
    end

    config.vm.provision 'Configure timezone', type: 'shell' do |s|
      s.path = script_dir + '/timezone.sh'
    end

    # Configure The Public Key For SSH Access
    if settings.include? 'authorize'
      if File.exist? File.expand_path(settings['authorize'])
        config.vm.provision "setting authorize key", type: "shell" do |s|
          s.inline = "echo $1 | grep -xq \"$1\" /home/vagrant/.ssh/authorized_keys || echo \"\n$1\" | tee -a /home/vagrant/.ssh/authorized_keys"
          s.args = [File.read(File.expand_path(settings['authorize']))]
        end
      end
    end

    # Copy The SSH Private Keys To The Box
    if settings.include? 'keys'
      if settings['keys'].to_s.length.zero?
        puts 'Check your Homestead.yaml file, you have no private key(s) specified.'
        exit
      end
      settings['keys'].each do |key|
        if File.exist? File.expand_path(key)
          config.vm.provision "setting authorize permissions for #{key.split('/').last}", type: "shell" do |s|
            s.privileged = false
            s.inline = "echo \"$1\" > /home/vagrant/.ssh/$2 && chmod 600 /home/vagrant/.ssh/$2"
            s.args = [File.read(File.expand_path(key)), key.split('/').last]
          end
        else
          puts 'Check your Homestead.yaml (or Homestead.json) file, the path to your private key does not exist.'
          exit
        end
      end
    end

    # Copy User Files Over to VM
    if settings.include? 'copy'
      settings['copy'].each do |file|
        config.vm.provision 'file' do |f|
          f.source = File.expand_path(file['from'])
          f.destination = file['to'].chomp('/') + '/' + file['from'].split('/').last
        end
      end
    end

    # Register All Of The Configured Shared Folders
    if settings.include? 'folders'
      settings['folders'].each do |folder|
        if File.exist? File.expand_path(folder['map'])
          mount_opts = []

          if ENV['VAGRANT_DEFAULT_PROVIDER'] == 'hyperv'
            folder['type'] = 'smb'
          end

          if ENV['VAGRANT_DEFAULT_PROVIDER'] == 'libvirt'
            folder['type'] ||= 'virtiofs'
          end

          if folder['type'] == 'nfs'
            mount_opts = folder['mount_options'] ? folder['mount_options'] : ['actimeo=1', 'nolock']

            # Ubuntu 22.04 does not support NFS UDP, so we need to ensure it is disabled
            nfs_options = {nfs_udp: false}
          elsif folder['type'] == 'smb'
            mount_opts = folder['mount_options'] ? folder['mount_options'] : ['vers=3.02', 'mfsymlinks']

            smb_creds = {smb_host: folder['smb_host'], smb_username: folder['smb_username'], smb_password: folder['smb_password']}
          end
          
          # For b/w compatibility keep separate 'mount_opts', but merge with options
          options = (folder['options'] || {})
            .merge({ mount_options: mount_opts })
            .merge(smb_creds || {})
            .merge(nfs_options || {})

          # Double-splat (**) operator only works with symbol keys, so convert
          options.keys.each{|k| options[k.to_sym] = options.delete(k) }

          config.vm.synced_folder folder['map'], folder['to'], type: folder['type'] ||= nil, **options

          # Bindfs support to fix shared folder (NFS) permission issue on Mac
          if folder['type'] == 'nfs' && Vagrant.has_plugin?('vagrant-bindfs')
            config.bindfs.bind_folder folder['to'], folder['to']
          end
        else
          config.vm.provision 'shell' do |s|
            s.inline = ">&2 echo \"Unable to mount one of your folders. Please check your folders in Homestead.yaml\""
          end
        end
      end
    end

    # use virtiofs for /vagrant mount when using libvirt provider
    if ENV['VAGRANT_DEFAULT_PROVIDER'] == 'libvirt'
      config.vm.synced_folder "./", "/vagrant", type: "virtiofs"
    end

    # Creates folder for opt-in features lockfiles
    config.vm.provision "mk_features", type: "shell", inline: "mkdir -p /home/vagrant/.homestead-features"
    config.vm.provision "own_features", type: "shell", inline: "chown -Rf vagrant:vagrant /home/vagrant/.homestead-features"

    config.vm.provision 'file' do |f|
      f.source = script_dir + '/hs-mirror.py'
      f.destination = '/home/vagrant/.homestead-features/mirror.py'
    end
    config.vm.provision 'Configure mirrors', type: 'shell' do |s|
      s.inline = <<~'SH'
        set -eu
        install -m 0755 /home/vagrant/.homestead-features/mirror.py /usr/local/bin/mirror
        sudo -Hu vagrant /usr/local/bin/mirror --provision "$@"
      SH
      s.args = mirrors
    end

    config.vm.provision 'Configure project runtimes', type: 'shell' do |s|
      s.path = script_dir + '/configure-runtimes.sh'
      s.args = [cli, node, *projects.values.map(&:last).uniq]
      s.env = {'HS_PROJECTS'=>Base64.strict_encode64(JSON.generate(projects)),
               'HS_LIMITS'=>Base64.strict_encode64(JSON.generate(limits))}
    end

    # Install opt-in features
    if settings.has_key?('features')
      if settings.has_key?('in-flight-service')
        config.vm.provision 'shell' do |s|
          s.name = 'Running our in-flight-service.'
          s.path = script_dir + '/in-flight-service.sh'
        end
      end

      if enabled.any? { |name| !name.match?(/\Aphp[0-9]/) }
        config.vm.provision 'apt_update', type: 'shell', inline: 'apt-get -o Acquire::Retries=4 update --error-on=any'
      end

      settings['features'].each do |feature|
        feature_name = feature.keys[0]
        next if feature_name.match?(/\Aphp[0-9]/)
        feature_variables = feature[feature_name]
        feature_path = script_dir + "/features/" + feature_name + ".sh"

        # Check for boolean parameters
        # Compares against true/false to show that it really means "<feature>: <boolean>"
        if feature_variables == false
          config.vm.provision "shell", inline: "echo Ignoring feature: #{feature_name} because it is set to false \n"
          next
        elsif feature_variables == true
          # If feature_arguments is true, set it to empty, so it could be passed to script without problem
          feature_variables = {}
        end

        if feature_name == 'dockstead'
          feature_variables = {'advertise_addr' => settings['ip']}.merge(feature_variables)
        end

        # Check if feature really exists
        if !File.exist? File.expand_path(feature_path)
          raise ArgumentError, "Unknown feature: #{feature_name}"
        end

        config.vm.provision "shell" do |s|
          s.name = "Installing " + feature_name
          s.path = feature_path
          s.env = feature_variables.transform_values { |v| v.is_a?(Array) ? v.join(' ') : v.to_s }
          s.sensitive = true
        end
      end
    end

    # Switch back to Nginx when the last Apache site is removed.
    if sites.none? { |site| %w[apache apache-proxy].include?(site['type']) }
      config.vm.provision 'Select Nginx', type: 'shell', inline: 'systemctl disable --now apache2 && systemctl enable nginx'
    end

    # Clear any existing nginx sites
    config.vm.provision 'shell' do |s|
      s.path = script_dir + '/clear-nginx.sh'
      s.args = sites.map { |site| site.fetch('map') }
    end

    # Clear any Homestead sites and insert markers in /etc/hosts
    config.vm.provision 'shell' do |s|
      s.path = script_dir + '/hosts-reset.sh'
    end

    # Install All The Configured Nginx Sites
    if settings.include? 'sites'

      settings['sites'].each do |site|

        type = site['type']
        tls = site.fetch('ssl', type == 'thinkphp' ? false : 443)
        unless tls == false && type == 'thinkphp'
          raise ArgumentError, 'ssl must be a port' unless tls.to_s.match?(/\A[1-9]\d{0,4}\z/) && tls.to_i <= 65535
        end
        if site.key?('port') && !(site['port'].to_s.match?(/\A[1-9]\d{0,4}\z/) && site['port'].to_i <= 65535)
          raise ArgumentError, 'Invalid HTTP port'
        end
        listen80 = site.fetch('listen80', true)
        unless [true, false].include?(listen80) && (listen80 || (site['port'] && site['port'].to_i != 80))
          raise ArgumentError, 'listen80: false requires an independent HTTP port'
        end
        if tls
          config.vm.provision 'shell' do |s|
            s.name = 'Creating Certificate: ' + site['map']
            s.path = script_dir + '/create-certificate.sh'
            s.args = [site['map']]
          end

          if site['wildcard'] == 'yes'
            config.vm.provision 'shell' do |s|
              s.name = 'Creating Wildcard Certificate: *.' + site['map']
              s.path = script_dir + '/create-certificate.sh'
              s.args = ['*.' + site['map']]
            end
          end

        end

        index, fallback = site_entries(site, type)
        site['xhgui'] = site['xhgui'].to_s if site.key?('xhgui')
        load_balancer = settings['load_balancer'] ||= false
        http_port = load_balancer ? '8111' : '80'
        https_port = load_balancer ? '8112' : '443'

        config.vm.provision 'shell' do |s|
          s.name = 'Creating Site: ' + site['map']
          if site.include? 'params'
            params = '('
            site['params'].each do |param|
              params += ' [' + param['key'] + ']=' + param['value']
            end
            params += ' )'
          end
          if site.include? 'headers'
            headers = '('
            site['headers'].each do |header|
              headers += ' [' + header['key'] + ']=' + header['value']
            end
            headers += ' )'
          end
          if site.include? 'rewrites'
            rewrites = '('
            site['rewrites'].each do |rewrite|
              rewrites += ' [' + rewrite['map'] + ']=' + "'" + rewrite['to'] + "'"
            end
            rewrites += ' )'
            # Escape variables for bash
            rewrites.gsub! '$', '\$'
          end

          # Convert the site & any options to an array of arguments passed to the
          # specific site type script (defaults to laravel)
          s.path = site_script(type)
          extra = listen80 && !load_balancer && site.fetch('port', 80).to_i != 80
          s.env = {'HS_EXTRA_PORT'=>extra ? '80' : '', 'HS_TLS'=>tls ? 'on' : 'off'}
          s.args = [
              site['map'],                # $1
              site['to'],                 # $2
              site['port'] ||= http_port, # $3
              tls ? (site['ssl'] || https_port) : '', # $4
              site['php'] || '',          # $5
              params ||= '',              # $6
              site['xhgui'] ||= '',       # $7
              site['exec'] ||= 'false',   # $8
              headers ||= '',             # $9
              rewrites ||= '',             # $10
              site['prod'] ||='',         # $11
              index,                      # $12
              fallback                    # $13
          ]

          # Should we use the wildcard ssl?
          if tls && (site['wildcard'] == 'yes' || site['use_wildcard'] == 'yes')
            if site['use_wildcard'] != 'no'
              if site['type'] != 'apache'
                config.vm.provision 'shell' do |s|
                  s.inline = "sed -i \"s/$1.crt/*.$1.crt/\" /etc/nginx/sites-available/$1"
                  s.args = [site['map']]
                end

                config.vm.provision 'shell' do |s|
                  s.inline = "sed -i \"s/$1.key/*.$1.key/\" /etc/nginx/sites-available/$1"
                  s.args = [site['map']]
                end
              else
                config.vm.provision 'shell' do |s|
                  s.inline = "sed -i \"s/$1.crt/*.$1.crt/\" /etc/apache2/sites-available/$1-ssl.conf"
                  s.args = [site['map']]
                end

                config.vm.provision 'shell' do |s|
                  s.inline = "sed -i \"s/$1.key/*.$1.key/\" /etc/apache2/sites-available/$1-ssl.conf"
                  s.args = [site['map']]
                end
              end
            end
          end

          unless index.empty?
            config.vm.provision 'Check entry: ' + site['map'], type: 'shell' do |s|
              s.args = [site['to'], fallback.end_with?('.php') ? fallback : '-', *index.split]
              s.inline = <<~'SH'
                root=$1; entry=$2; shift 2; found=no
                for file in "$@"; do if test -f "$root/$file"; then found=yes; break; fi; done
                if test "$found" = no; then echo "Warning: no index found in $root" >&2; fi
                if test "$entry" != - && ! test -f "$root/$entry"; then echo "Warning: missing $root/$entry" >&2; fi
              SH
            end
          end

          # generate pm2 json config file
          if site['pm2']
            config.vm.provision "shell" do |s2|
              s2.name = 'Creating Site Ecosystem for pm2: ' + site['map']
              s2.path = script_dir + "/create-ecosystem.sh"
              s2.args = Array.new
              s2.args << site['pm2'][0]['name']
              s2.args << site['pm2'][0]['script'] ||= "npm"
              s2.args << site['pm2'][0]['args'] ||= "run serve"
              s2.args << site['pm2'][0]['cwd']
            end
          end

          if site['xhgui'] == 'true'
            config.vm.provision 'shell' do |s|
              s.path = script_dir + '/features/mongodb.sh'
            end

            config.vm.provision 'shell' do |s|
              s.path = script_dir + '/install-xhgui.sh'
            end

            config.vm.provision 'shell' do |s|
              s.inline = 'ln -sf /opt/xhgui/webroot ' + site['to'] + '/xhgui'
            end
          else
            config.vm.provision 'shell' do |s|
              s.inline = 'if [ -L "$1" ] && [ "$(readlink "$1")" = /opt/xhgui/webroot ]; then unlink "$1"; fi'
              s.args = [site['to'].to_s + '/xhgui']
            end
          end

        end

        config.vm.provision 'shell' do |s|
          s.path = script_dir + "/hosts-add.sh"
          s.args = ['127.0.0.1', site['map']]
        end

        # Configure The Cron Schedule
        if site.has_key?('schedule')
          config.vm.provision 'shell' do |s|
            s.name = 'Creating Schedule'

            if site['schedule']
              s.path = script_dir + '/cron-schedule.sh'
              s.args = [site['map'].tr('^A-Za-z0-9', ''), site['to'], site['php'] ||= '']
            else
              s.inline = "rm -f /etc/cron.d/$1"
              s.args = [site['map'].tr('^A-Za-z0-9', '')]
            end
          end
        else
          config.vm.provision 'shell' do |s|
            s.name = 'Checking for old Schedule'
            s.inline = "rm -f /etc/cron.d/$1"
            s.args = [site['map'].tr('^A-Za-z0-9', '')]
          end
        end
      end
    end

    if settings['load_balancer'] && !sites.empty?
      certificate = sites.reverse.find { |site| site.fetch('ssl', site['type'] != 'thinkphp') }
      config.vm.provision 'shell' do |s|
        s.path = script_dir + '/install-load-balancer.sh'
        s.args = certificate ? [certificate['map']] : []
      end
    end

    config.vm.provision 'Changing PHP CLI Version', type: 'shell' do |s|
      s.path = script_dir + '/php-select.sh'
      s.args = [cli]
    end

    config.vm.provision 'Configure PHP environment', type: 'shell' do |s|
      s.path = script_dir + '/php-environment.py'
      s.sensitive = true
      s.env = {'HOMESTEAD_VARS' => Base64.strict_encode64(JSON.generate(settings['variables'] || []))}
    end

    config.vm.provision 'Manage PHP-FPM', type: 'shell' do |s|
      s.path = script_dir + '/php-fpm.sh'
      s.args = versions.uniq
    end

    config.vm.provision 'shell' do |s|
      s.name = 'Restarting Cron'
      s.inline = 'sudo service cron restart'
    end

    config.vm.provision 'shell' do |s|
      s.name = 'Restart Webserver'
      s.path = script_dir + '/restart-webserver.sh'
    end

    # Configure All Of The Configured Databases
    if settings.has_key?('databases')
      settings['databases'].each do |db|
        raise ArgumentError, 'Invalid database name' unless db.to_s.match?(/\A[a-zA-Z0-9_-]+\z/)
        if (enabled.include? 'mysql') || (enabled.include? 'mariadb')
          config.vm.provision 'shell' do |s|
            s.name = 'Creating MySQL / MariaDB Database: ' + db
            s.path = script_dir + '/create-mysql.sh'
            s.args = [db]
          end
        end

        if enabled.include? 'postgresql'
          config.vm.provision 'shell' do |s|
            s.name = 'Creating Postgres Database: ' + db
            s.path = script_dir + '/create-postgres.sh'
            s.args = [db]
          end
        end

        if enabled.include? 'mongodb'
          config.vm.provision 'shell' do |s|
            s.name = 'Creating Mongo Database: ' + db
            s.path = script_dir + '/create-mongo.sh'
            s.args = [db]
          end
        end

        if enabled.include? 'couchdb'
          config.vm.provision 'shell' do |s|
            s.name = 'Creating Couch Database: ' + db
            s.path = script_dir + '/create-couch.sh'
            s.args = [db]
          end
        end

        if enabled.include? 'influxdb'
          config.vm.provision 'shell' do |s|
            s.name = 'Creating InfluxDB Database: ' + db
            s.path = script_dir + '/create-influxdb.sh'
            s.args = [db]
          end
        end

      end
    end

    # Enable Services
    if settings.has_key?('services')
      settings['services'].each do |service|
        service['enabled'].each do |enable_service|
          config.vm.provision "enable #{enable_service}", type: "shell", inline: "sudo systemctl enable #{enable_service}"
          config.vm.provision "start #{enable_service}", type: "shell", inline: "sudo systemctl start #{enable_service}"
        end if service.include?('enabled')

        service['disabled'].each do |disable_service|
          config.vm.provision "disable #{disable_service}", type: "shell", inline: "sudo systemctl disable #{disable_service}"
          config.vm.provision "stop #{disable_service}", type: "shell", inline: "sudo systemctl stop #{disable_service}"
        end if service.include?('disabled')
      end
    end

    # Create Minio Buckets
    if settings.has_key?('buckets') && enabled.include?('minio')
      settings['buckets'].each do |bucket|
        config.vm.provision 'shell' do |s|
          s.name = 'Creating Minio Bucket: ' + bucket['name']
          s.path = script_dir + '/create-minio-bucket.sh'
          s.args = [bucket['name'], bucket['policy'] || 'none']
        end
      end
    end

    if settings['update_composer']
      config.vm.provision 'Update Composer', type: 'shell', inline: "/usr/bin/php#{DEFAULT_PHP} /usr/local/bin/composer211 self-update --no-progress"
    end

    # Add config file for ngrok
    config.vm.provision 'shell' do |s|
      s.path = script_dir + '/create-ngrok.sh'
      s.args = [settings['ip']]
      s.privileged = false
    end

    config.vm.provision 'shell' do |s|
      s.name = 'Update motd'
      s.inline = 'if systemctl is-enabled --quiet motd-news.timer; then systemctl start motd-news.timer; fi'
    end

    if settings.has_key?('backup') && settings['backup'] && (Vagrant::VERSION >= '2.1.0' || Vagrant.has_plugin?('vagrant-triggers'))
      dir_prefix = '/vagrant/.backup'

      # Loop over each DB
      Array(settings['databases']).each do |database|
        # Backup MySQL/MariaDB
        if (enabled.include? 'mysql') || (enabled.include? 'mariadb')
          Homestead.backup_mysql(database, "#{dir_prefix}/mysql_backup", config)
        end
        # Backup PostgreSQL
        if enabled.include? 'postgresql'
          Homestead.backup_postgres(database, "#{dir_prefix}/postgres_backup", config)
        end
        # Backup MongoDB
        if enabled.include? 'mongodb'
          Homestead.backup_mongodb(database, "#{dir_prefix}/mongodb_backup", config)
        end
      end
    end

  end

  def self.backup_mysql(database, dir, config)
    now = Time.now.strftime("%Y%m%d%H%M")
    config.trigger.before :destroy do |trigger|
      trigger.warn = "Backing up mysql database #{database}..."
      trigger.run_remote = {inline: "mkdir -p #{dir}/#{now} && mysqldump --routines #{database} > #{dir}/#{now}/#{database}-#{now}.sql"}
    end
  end

  def self.backup_postgres(database, dir, config)
    now = Time.now.strftime("%Y%m%d%H%M")
    config.trigger.before :destroy do |trigger|
      trigger.warn = "Backing up postgres database #{database}..."
      trigger.run_remote = {inline: "mkdir -p #{dir}/#{now} && echo localhost:5432:#{database}:homestead:secret > ~/.pgpass && chmod 600 ~/.pgpass && pg_dump -U homestead -h localhost #{database} > #{dir}/#{now}/#{database}-#{now}.sql"}
    end
  end

  def self.backup_mongodb(database, dir, config)
    now = Time.now.strftime("%Y%m%d%H%M")
    config.trigger.before :destroy do |trigger|
      trigger.warn = "Backing up mongodb database #{database}..."
      trigger.run_remote = {inline: "mkdir -p #{dir}/#{now} && mongodump --db #{database} --out #{dir}/#{now}"}
    end
  end
end
