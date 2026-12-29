variable "validation_only" {
  type    = bool
  default = false
}
variable "box_version" {
  type    = string
  default = "15.0.1"
  validation {
    condition     = can(regex("^15\\.[0-9]+\\.[0-9]+$", var.box_version))
    error_message = "Expected a 15.x.y Box version."
  }
}
variable "use_cache" {
  type    = bool
  default = false
}
variable "arch" {
  type = string
  validation {
    condition     = contains(["amd64", "arm64"], var.arch)
    error_message = "Expected amd64 or arm64."
  }
}
variable "provider" {
  type = string
  validation {
    condition     = contains(["parallels", "virtualbox", "vmware"], var.provider)
    error_message = "Expected parallels, virtualbox or vmware."
  }
}
locals {
  arm      = var.arch == "arm64"
  iso_root = local.arm ? "https://cdimage.ubuntu.com/releases/noble/release" : "https://releases.ubuntu.com/noble"
  iso_name = "ubuntu-24.04.5-live-server-${var.arch}.iso"
  iso_path = abspath("${path.root}/../../builds/${local.iso_name}")
  iso      = fileexists(local.iso_path) ? local.iso_path : "${local.iso_root}/${local.iso_name}"
  checksum = local.arm ? "sha256:f12484464c7d4d73e2167e0a7dbda1e669f8fae9bcf778dc0944937034b320cb" : "sha256:97f3d7ffb032c3eb3b23d2c8be9cc76e60c2c1f2c0146ba5ba9fe01cafae0fd8"
  name     = "homestead-${var.box_version}-${var.arch}-${var.provider}"
  cache    = abspath("${path.root}/../../builds/cache/noble-${var.arch}.tar")
  output   = abspath("${path.root}/../../builds/${var.validation_only ? "validate/" : ""}${local.name}")
  boot     = ["<wait>e<wait><down><down><down><end> autoinstall ds=nocloud-net\\;s=http://{{.HTTPIP}}:{{.HTTPPort}}/ubuntu/<wait><f10><wait>"]
  shutdown = "sudo -n shutdown -P now"
  run      = "sudo -n {{ .Vars }} bash -e '{{ .Path }}'"
}
source "parallels-iso" "noble" {
  guest_os_type          = "ubuntu"
  parallels_tools_flavor = local.arm ? "lin-arm" : "lin"
  parallels_tools_mode   = "upload"
  prlctl                 = [["set", "{{.Name}}", "--3d-accelerate", "off"], ["set", "{{.Name}}", "--videosize", "16"]]
  iso_url                = local.arm && !var.validation_only ? replace(local.iso_path, ".iso", ".autoinstall.iso") : local.iso
  iso_checksum           = local.arm && !var.validation_only ? "sha256:06d8b1e6574c7eb4acb43d2e147a83420f04aece95d6fad333da73f87cc5f874" : local.checksum
  vm_name                = local.name
  output_directory       = local.output
  # Keep the installer independent of host VPN routes and HTTP interface selection.
  cd_label         = "cidata"
  cd_files         = ["${path.root}/http/ubuntu/user-data", "${path.root}/http/ubuntu/meta-data"]
  boot_command     = local.arm ? [] : ["e<wait><down><down><down><end> autoinstall ds=nocloud<wait><f10><wait>"]
  boot_wait        = local.arm ? "0s" : "10s"
  cpus             = 4
  memory           = 6144
  disk_size        = 65536
  ssh_username     = "vagrant"
  ssh_password     = "vagrant"
  ssh_timeout      = "90m"
  shutdown_command = local.shutdown
}
source "virtualbox-iso" "noble" {
  guest_os_type           = local.arm ? "Ubuntu24_LTS_arm64" : "Ubuntu_64"
  firmware                = "efi"
  hard_drive_interface    = "virtio"
  iso_interface           = "virtio"
  guest_additions_mode    = "upload"
  guest_additions_path    = "VBoxGuestAdditions_{{ .Version }}.iso"
  virtualbox_version_file = ".vbox_version"
  vboxmanage = concat([
    ["modifyvm", "{{.Name}}", "--nat-localhostreachable1", "on"],
    ["modifyvm", "{{.Name}}", "--cableconnected1", "on"],
    ["modifyvm", "{{.Name}}", "--usb-xhci", "on"],
    ["modifyvm", "{{.Name}}", "--keyboard", "usb"]
  ], local.arm ? [["modifyvm", "{{.Name}}", "--chipset", "armv8virtual"], ["modifyvm", "{{.Name}}", "--graphicscontroller", "qemuramfb"]] : [])
  iso_url          = local.iso
  iso_checksum     = local.checksum
  vm_name          = local.name
  output_directory = local.output
  http_directory   = "${path.root}/http"
  boot_command     = local.boot
  boot_wait        = "10s"
  cpus             = 4
  memory           = 6144
  disk_size        = 65536
  ssh_username     = "vagrant"
  ssh_password     = "vagrant"
  ssh_timeout      = "45m"
  shutdown_command = local.shutdown
}
source "vmware-iso" "noble" {
  guest_os_type        = local.arm ? "arm-ubuntu-64" : "ubuntu-64"
  firmware             = "efi"
  disk_adapter_type    = "nvme"
  cdrom_adapter_type   = "sata"
  network_adapter_type = "vmxnet3"
  version              = 21
  tools_mode           = "disable"
  iso_url              = local.iso
  iso_checksum         = local.checksum
  vm_name              = local.name
  output_directory     = local.output
  http_directory       = "${path.root}/http"
  boot_command         = local.boot
  boot_wait            = "10s"
  cpus                 = 4
  memory               = 6144
  disk_size            = 65536
  ssh_username         = "vagrant"
  ssh_password         = "vagrant"
  ssh_timeout          = "45m"
  shutdown_command     = local.shutdown
}
build {
  sources = ["source.${var.provider}-iso.noble"]
  provisioner "file" {
    sources     = ["${path.root}/../noble/cache.py", "${path.root}/../../homestead/scripts/hs-mirror.py"]
    destination = "/home/vagrant/"
  }
  provisioner "file" {
    # The NoCloud metadata file is empty: a cold build restores nothing.
    source      = var.use_cache && fileexists(local.cache) ? local.cache : "${path.root}/http/ubuntu/meta-data"
    destination = "/home/vagrant/cache-in.tar"
  }
  provisioner "shell" {
    execute_command  = local.run
    environment_vars = ["TARGET_ARCH=${var.arch}"]
    script           = "${path.root}/../noble/base.sh"
  }
  provisioner "shell" {
    execute_command   = local.run
    expect_disconnect = true
    pause_after       = "30s"
    script            = "${path.root}/bento/guest_tools_${var.provider}.sh"
  }
  provisioner "file" {
    sources     = [for file in ["php-versions", "php-select.sh", "php-fpm.sh", "configure-runtimes.sh", "aliases"] : "${path.root}/../../homestead/${file == "aliases" ? "resources" : "scripts"}/${file}"]
    destination = "/home/vagrant/"
  }
  provisioner "file" {
    source      = "${path.root}/../noble/"
    destination = "/home/vagrant/"
  }
  provisioner "shell" {
    execute_command = local.run
    inline          = ["cd /home/vagrant", "bash php.sh"]
  }
  provisioner "shell" {
    execute_command = local.run
    script          = "${path.root}/../../homestead/scripts/timezone.sh"
  }
  provisioner "shell" {
    execute_command = local.run
    inline          = ["cd /home/vagrant", "bash services.sh", "bash verify.sh", "python3 cache.py save"]
  }
  provisioner "file" {
    direction   = "download"
    source      = "/home/vagrant/cache-out.tar"
    destination = "${local.output}.cache.tar"
  }
  provisioner "shell" {
    execute_command = local.run
    scripts         = ["${path.root}/bento/networking_ubuntu.sh", "${path.root}/../noble/seal.sh"]
  }
  post-processor "vagrant" {
    architecture      = var.arch
    compression_level = 6
    output            = "${local.output}.box"
  }
}
