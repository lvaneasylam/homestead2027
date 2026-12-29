# macOS only: launchd owns the low sockets. The relay runs unprivileged and
# connects to a fixed private IPv4 address, never to a URL or shell command.
require 'ipaddr'
require 'yaml'
require 'json'
require_relative 'ssh-ports'

module HomesteadMacPorts
  LABEL = 'local.homestead2027.ports'.freeze
  # Vagrant loads the job; macOS should not reserve ports on reboot without the VM.
  FILE = "/Library/Application Support/#{LABEL}.plist".freeze
  SERVICE = "system/#{LABEL}".freeze
  ACTIONS = %w[install start stop status uninstall].freeze

  def self.plan(settings)
    entries = settings.fetch('ports', []).select { |p| p['via'] == 'launchd' }
    return {} if entries.empty?
    raise ArgumentError, 'launchd requires port_transport: ssh' unless settings['port_transport'] == 'ssh'
    ip = settings.fetch('ip', '').to_s
    unless ip.match?(/\A\d+\.\d+\.\d+\.\d+\z/) && IPAddr.new(ip).ipv4? && IPAddr.new(ip).private?
      raise ArgumentError, 'Set ip to a fixed private IPv4 address'
    end
    pairs = HomesteadSSHPorts.mappings(entries.map { |p| p.merge('host'=>p['host'] || p['send'], 'guest'=>p['guest'] || p['to']) })
    unless pairs.keys.all? { |port| port < 1024 } && pairs.values.uniq.size == 1
      raise ArgumentError, 'launchd requires low TCP ports mapped to one guest port'
    end
    {ip: ip, ports: pairs.keys.sort, guest: pairs.values.first}
  end

  def self.plist(ip:, ports:, guest:)
    sockets = ports.flat_map do |port|
      [['IPv4', '127.0.0.1'], ['IPv6', '::1']].map do |family, address|
        "<dict><key>SockFamily</key><string>#{family}</string>" \
        "<key>SockNodeName</key><string>#{address}</string>" \
        "<key>SockServiceName</key><integer>#{port}</integer>" \
        '<key>SockType</key><string>stream</string><key>SockProtocol</key><string>TCP</string></dict>'
      end
    end
    args = ['/usr/bin/nc', '-4', '-n', '-G', '4', '-w', '90', ip, guest]
    <<~XML
      <?xml version="1.0" encoding="UTF-8"?>
      <plist version="1.0"><dict>
      <key>Label</key><string>#{LABEL}</string>
      <key>UserName</key><string>nobody</string>
      <key>ProgramArguments</key><array>#{args.map { |arg| "<string>#{arg}</string>" }.join}</array>
      <key>inetdCompatibility</key><dict><key>Wait</key><false/></dict>
      <key>Sockets</key><dict><key>Listeners</key><array>#{sockets.join}</array></dict></dict></plist>
    XML
  end

  def self.loaded?
    system('/bin/launchctl', 'print', SERVICE, out: File::NULL, err: File::NULL)
  end

  def self.manage(action, settings)
    abort 'This command requires macOS' unless RUBY_PLATFORM.include?('darwin')
    abort "Usage: ruby scripts/macos-ports.rb #{ACTIONS.join('|')}" unless ACTIONS.include?(action)
    mapping = plan(settings)
    abort 'No via: launchd mappings configured' if mapping.empty?
    xml = plist(**mapping)
    installed = File.exist?(FILE)
    if File.symlink?(FILE) || (installed && (!File.file?(FILE) || File.stat(FILE).uid != 0 || File.read(FILE) != xml))
      abort "Refusing to change a different configuration: #{FILE}. Use the original YAML to uninstall first."
    end
    active = loaded?
    puts "#{LABEL}: installed=#{installed}, loaded=#{active}; loopback #{mapping[:ports].join(',')} -> #{mapping[:ip]}:#{mapping[:guest]}"
    return if action == 'status'
    abort 'Another job already owns the label' if active && !installed
    return if (action == 'stop' && !active) || (action == 'uninstall' && !installed)
    return if %w[install start].include?(action) && active
    abort 'Run install first' if action == 'start' && !installed
    # No privileged script file, source tree path, or environment variable is consumed by launchd.
    command = "set -eu\n"
    if !installed
      command << <<~SH
        umask 022
        set -C
        /bin/cat > '#{FILE}' <<'PLIST'
        #{xml.chomp}
        PLIST
        /usr/bin/plutil -lint '#{FILE}'
      SH
    else
      command << "test ! -L '#{FILE}'\n/usr/bin/cmp -s '#{FILE}' - <<'PLIST'\n#{xml}PLIST\n"
    end
    command << "/bin/launchctl bootout '#{SERVICE}'\n" if active
    command << "/bin/rm '#{FILE}'\n" if action == 'uninstall'
    command << "/bin/launchctl bootstrap system '#{FILE}'\n" if %w[install start].include?(action)
    prompt = "Homestead 2027: #{action} loopback TCP #{mapping[:ports].join(',')} -> #{mapping[:ip]}:#{mapping[:guest]}"
    ok = system('/usr/bin/osascript', '-e', 'on run argv', '-e',
                'do shell script (item 1 of argv) with administrator privileges with prompt (item 2 of argv)',
                '-e', 'end run', command, prompt)
    abort "#{action} failed; check status" unless ok
    abort 'Unexpected launchd state' unless loaded? == %w[install start].include?(action)
  end
end

if __FILE__ == $PROGRAM_NAME
  dir = File.expand_path('..', __dir__)
  yaml = File.join(dir, 'Homestead.yaml')
  settings = File.file?(yaml) ? YAML.safe_load(File.read(yaml)) : JSON.parse(File.read(File.join(dir, 'Homestead.json')))
  HomesteadMacPorts.manage(ARGV.fetch(0, ''), settings)
end
