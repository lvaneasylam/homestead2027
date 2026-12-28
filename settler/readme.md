> Homestead 2027: see [the project guide](../README.md) for Ubuntu 24.04. The following upstream instructions describe the legacy release only.

# Laravel Settler

The scripts that build the Laravel Homestead development environment. 

End result can be found at https://app.vagrantup.com/laravel/boxes/homestead

## Usage

You probably don't want this repo, follow instructions at https://laravel.com/docs/homestead instead.

If you know what you are doing:

* Clone [chef/bento](https://github.com/chef/bento) into same top level folder as this repo.
* Run `./bin/link-to-bento.sh`
* Run `cd ../bento` and work there for the remainder.
* Follow normal [Packer](https://github.com/chef/bento?tab=readme-ov-file#using-packer) practice of building `ubuntu/ubuntu-20.04-amd64.json`
