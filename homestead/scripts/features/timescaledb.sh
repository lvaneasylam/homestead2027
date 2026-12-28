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

if [ -f /home/$WSL_USER_NAME/.homestead-features/timescale ]
then
    echo "TimescaleDB already installed."
    exit 0
fi

curl -fsSL https://packagecloud.io/timescale/timescaledb/gpgkey | sudo gpg --batch --yes --dearmor -o /etc/apt/keyrings/timescaledb.gpg
echo 'deb [signed-by=/etc/apt/keyrings/timescaledb.gpg] https://packagecloud.io/timescale/timescaledb/ubuntu/ noble main' | sudo tee /etc/apt/sources.list.d/timescaledb.list

sudo apt-get update
sudo apt-get -y install timescaledb-2-postgresql-16

sudo timescaledb-tune --quiet --yes
printf "\ntimescaledb.telemetry_level=off\n" | sudo tee -a /etc/postgresql/16/main/postgresql.conf

sudo service postgresql restart

chown -Rf $WSL_USER_NAME:$WSL_USER_GROUP /home/$WSL_USER_NAME/.homestead-features

touch /home/$WSL_USER_NAME/.homestead-features/timescale
