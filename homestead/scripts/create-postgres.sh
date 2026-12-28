#!/usr/bin/env bash
set -euo pipefail
[[ $1 =~ ^[[:alnum:]_-]+$ ]] || exit 2
exists=$(sudo -u postgres psql -At -v ON_ERROR_STOP=1 -c "SELECT 1 FROM pg_database WHERE datname='$1'")
if [[ $exists != 1 ]]; then sudo -u postgres createdb -O homestead -- "$1"; fi
