#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
curl -fsSL https://couchdb.apache.org/repo/keys.asc | gpg --batch --yes --dearmor -o /etc/apt/keyrings/couchdb.gpg
echo 'deb [signed-by=/etc/apt/keyrings/couchdb.gpg] https://apache.jfrog.io/artifactory/couchdb-deb/ noble main' > /etc/apt/sources.list.d/couchdb.list
apt-get update --error-on=any
debconf-set-selections <<'ANSWERS'
couchdb couchdb/mode select standalone
couchdb couchdb/bindaddress string 127.0.0.1
couchdb couchdb/adminpass password secret
couchdb couchdb/adminpass_again password secret
ANSWERS
apt-get install -y couchdb
systemctl enable --now couchdb
curl --retry 8 --retry-connrefused -fsS http://127.0.0.1:5984/_up
