# Optional loopback-only TCP forwarding. Provider NAT cannot reach a guest's localhost.
module HomesteadSSHPorts
  def self.mappings(ports)
    result = {}
    ports.each do |port|
      host, guest = port.values_at('host', 'guest').map do |value|
        unless value.to_s.match?(/\A[1-9][0-9]{0,4}\z/) && value.to_i <= 65535
          raise ArgumentError, 'SSH ports must be integers from 1 to 65535'
        end
        value.to_i
      end
      raise ArgumentError, 'SSH forwarding requires TCP' unless port.fetch('protocol', 'tcp') == 'tcp'
      raise ArgumentError, "Duplicate host port #{host}" if result.key?(host)
      result[host] = guest
    end
    result
  end

  def self.socket(machine)
    id = machine.index_uuid
    raise 'Missing Vagrant machine ID' unless id.to_s.match?(/\A[0-9a-f-]{32,36}\z/i)
    File.join(machine.env.home_path, 'tmp', "hs-#{id}.sock")
  end

  def self.stop(machine)
    return unless machine.index_uuid
    path = socket(machine)
    return unless File.socket?(path)
    system('ssh', '-F', '/dev/null', '-S', path, '-O', 'exit', 'localhost') || raise('Cannot stop existing SSH forwards')
    50.times do
      return unless File.socket?(path)
      sleep 0.05
    end
    raise 'SSH forwards have not closed'
  end

  def self.start(machine, ports)
    stop(machine)
    return if ports.empty?
    info = machine.ssh_info or raise 'Vagrant SSH not ready'
    path = socket(machine)
    args = ['ssh', '-F', '/dev/null', '-fNMT', '-S', path, '-a', '-o', 'BatchMode=yes',
            '-o', 'IdentitiesOnly=yes', '-o', 'ExitOnForwardFailure=yes', '-o', 'ConnectTimeout=10',
            '-o', 'ServerAliveInterval=15', '-o', 'ServerAliveCountMax=3',
            '-o', 'StrictHostKeyChecking=accept-new', '-o', "HostKeyAlias=hs-#{machine.index_uuid}",
            '-o', "UserKnownHostsFile=\"#{path}.hosts\"", '-p', info.fetch(:port).to_s, '-l', info.fetch(:username)]
    info.fetch(:private_key_path).each { |key| args.concat(['-i', key]) }
    ports.each { |host, guest| args.concat(['-L', "127.0.0.1:#{host}:127.0.0.1:#{guest}"]) }
    system(*args, '--', info.fetch(:host)) || raise('Cannot open SSH port forwards; check SSH and host port availability')
    machine.ui.info("SSH forwards (127.0.0.1): #{ports.map { |h,g| "#{h}->#{g}" }.join(', ')}")
  end

  def self.configure(config, entries)
    ports = mappings(entries)
    config.trigger.before :halt, :suspend, :reload do |trigger|
      trigger.ruby { |_env, machine| HomesteadSSHPorts.stop(machine) }
    end
    config.trigger.after :up, :resume, :reload do |trigger|
      trigger.ruby { |_env, machine| HomesteadSSHPorts.start(machine, ports) }
    end
  end
end
