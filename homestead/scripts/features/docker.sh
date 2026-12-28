#!/usr/bin/env bash
set -euo pipefail
apt-get install -y docker.io docker-compose-v2
systemctl enable --now docker
usermod -aG docker vagrant
docker compose version
