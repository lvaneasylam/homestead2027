#!/usr/bin/env bash
set -euo pipefail
apt-get install -y python3-pip libssl-dev libffi-dev python3-dev python3-venv
venv=/home/vagrant/.venvs/homestead
sudo -Hu vagrant python3 -m venv "$venv"
sudo -Hu vagrant "$venv/bin/pip" install django numpy masonite
