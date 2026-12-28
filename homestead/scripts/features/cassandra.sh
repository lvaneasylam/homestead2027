#!/usr/bin/env bash
set -euo pipefail
curl -fsSL https://downloads.apache.org/cassandra/KEYS | gpg --batch --yes --dearmor -o /etc/apt/keyrings/cassandra.gpg
echo 'deb [signed-by=/etc/apt/keyrings/cassandra.gpg] https://debian.cassandra.apache.org 50x main' > /etc/apt/sources.list.d/cassandra.list
apt-get update --error-on=any
apt-get install -y openjdk-17-jre-headless cassandra
systemctl enable --now cassandra
echo 'Cassandra server only: legacy DataStax PHP binaries for Ubuntu 18.04 are not compatible with Noble.' >&2
