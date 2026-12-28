packer {
  required_version = ">= 1.11.0"
  required_plugins {
    parallels = {
      version = "= 1.2.8"
      source  = "github.com/parallels/parallels"
    }
    virtualbox = {
      version = "= 1.1.6"
      source  = "github.com/hashicorp/virtualbox"
    }
    vmware = {
      version = "= 2.1.7"
      source  = "github.com/hashicorp/vmware"
    }
    vagrant = {
      version = "= 1.1.7"
      source  = "github.com/hashicorp/vagrant"
    }
  }
}
