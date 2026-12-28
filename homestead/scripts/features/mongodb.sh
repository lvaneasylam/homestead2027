#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
curl -fsSL https://www.mongodb.org/static/pgp/server-8.0.asc | gpg --batch --yes --dearmor -o /etc/apt/keyrings/mongodb.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/mongodb.gpg] https://repo.mongodb.org/apt/ubuntu noble/mongodb-org/8.0 multiverse" > /etc/apt/sources.list.d/mongodb-org-8.0.list
apt-get update --error-on=any
mapfile -t php < /etc/homestead/php-versions
extensions=()
for v in "${php[@]}"; do extensions+=("php$v-mongodb"); done
apt-get install -y mongodb-org "${extensions[@]}"
systemctl enable --now mongod
for v in "${php[@]}"; do "php$v" --ri mongodb >/dev/null; done
for i in {1..30}; do
    if mongosh --quiet --eval 'db.runCommand({ping:1})'; then exit 0; fi
    sleep 1
done
exit 1
