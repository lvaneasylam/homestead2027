#!/usr/bin/env bash
set -eo pipefail

if [ -f ~/.homestead-features/wsl_user_name ]; then
    WSL_USER_NAME="$(cat ~/.homestead-features/wsl_user_name)"
    WSL_USER_GROUP="$(cat ~/.homestead-features/wsl_user_group)"
else
    WSL_USER_NAME=vagrant
    WSL_USER_GROUP=vagrant
fi

export DEBIAN_FRONTEND=noninteractive

if [ -f /home/$WSL_USER_NAME/.homestead-features/openresty ]
then
    echo "openresty already installed."
    exit 0
fi

# Install Openresty
curl -fsSL https://openresty.org/package/pubkey.gpg | sudo gpg --batch --yes --dearmor -o /etc/apt/keyrings/openresty.gpg
repo=ubuntu
if [[ $(dpkg --print-architecture) == arm64 ]]; then repo=arm64/ubuntu; fi
echo "deb [signed-by=/etc/apt/keyrings/openresty.gpg] https://openresty.org/package/$repo noble main" | sudo tee /etc/apt/sources.list.d/openresty.list

sudo apt-get update
trap 'systemctl start nginx' EXIT
sudo service nginx stop
sudo apt-get install -y openresty
sudo sed -i "s/listen\s*80;/listen\       8888;/g" /etc/openresty/nginx.conf

# Start Openresty

sudo service openresty restart
sudo service nginx start

touch /home/$WSL_USER_NAME/.homestead-features/openresty
chown -Rf $WSL_USER_NAME:$WSL_USER_GROUP /home/$WSL_USER_NAME/.homestead-features
