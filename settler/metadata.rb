require 'digest'
require 'json'
require 'uri'

box, target, arch = ARGV
provider = {'vmware' => 'vmware_desktop', 'parallels' => 'parallels', 'virtualbox' => 'virtualbox'}.fetch(target)
abort 'Expected amd64 or arm64' unless %w[amd64 arm64].include?(arch)
version = File.basename(box)[/\Ahomestead-(15\.\d+\.\d+)-#{arch}-#{target}\.box\z/, 1]
abort 'Missing Box or incorrect filename' unless File.size?(box) && version
url = URI::DEFAULT_PARSER.escape(File.realpath(box), /[^a-zA-Z0-9_.~\/-]/)
entry = {name: provider, architecture: arch, default_architecture: true, url: "file://#{url}",
         checksum_type: 'sha256', checksum: Digest::SHA256.file(box).hexdigest}
metadata = {name: 'local/homestead2027', versions: [{version: version, providers: [entry]}]}
File.write("#{box}.json", JSON.pretty_generate(metadata) + "\n")
puts "Vagrant metadata: #{box}.json"
