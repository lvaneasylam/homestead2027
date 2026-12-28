#!/usr/bin/env bash
set -euo pipefail
curl -fsSL https://debian.neo4j.com/neotechnology.gpg.key | gpg --batch --yes --dearmor -o /etc/apt/keyrings/neo4j.gpg
echo 'deb [signed-by=/etc/apt/keyrings/neo4j.gpg] https://debian.neo4j.com stable latest' > /etc/apt/sources.list.d/neo4j.list
apt-get update --error-on=any
apt-get install -y neo4j
if [[ ! -d /var/lib/neo4j/data/databases/system ]]; then
    sudo -u neo4j neo4j-admin dbms set-initial-password homestead-local
fi
systemctl enable --now neo4j
