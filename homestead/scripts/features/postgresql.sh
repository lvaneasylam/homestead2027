#!/usr/bin/env bash
set -euo pipefail
systemctl enable --now postgresql
systemctl start postgresql@16-main
sudo -u postgres psql -c 'SELECT 1'
