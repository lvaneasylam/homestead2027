#!/usr/bin/env bash
set -eo pipefail
exec /usr/local/sbin/homestead-database mariadb
