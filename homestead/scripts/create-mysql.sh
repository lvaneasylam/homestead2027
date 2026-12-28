#!/usr/bin/env bash
set -euo pipefail
[[ $1 =~ ^[[:alnum:]_-]+$ ]] || { echo 'Invalid database name' >&2; exit 2; }
mysql --no-defaults --protocol=socket -uroot -e "CREATE DATABASE IF NOT EXISTS \`$1\` DEFAULT CHARACTER SET utf8mb4 DEFAULT COLLATE utf8mb4_unicode_ci"
