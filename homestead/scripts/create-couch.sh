#!/usr/bin/env bash
set -euo pipefail
[[ $1 =~ ^[a-z][a-z0-9_-]*$ ]] || exit 2
status=$(curl -su admin:secret -o /dev/null -w '%{http_code}' -X PUT "http://127.0.0.1:5984/$1")
[[ $status == 201 || $status == 202 || $status == 412 ]]
