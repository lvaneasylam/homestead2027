#!/usr/bin/env bash
set -euo pipefail
v=${version:-9.9.0}
[[ $v =~ ^9\.[0-9]+\.[0-9]+$ ]] || exit 2
apt-get install -y openjdk-17-jre-headless php8.6-solr
if [[ ! -e /opt/solr/bin/solr ]]; then
    work=$(mktemp -d)
    cd "$work"
    base="https://archive.apache.org/dist/solr/solr/$v/solr-$v.tgz"
    curl -fsSL "$base" -o "solr-$v.tgz"
    checksum=$(curl -fsSL "$base.sha512" | awk '{print $1}')
    printf '%s  %s\n' "$checksum" "solr-$v.tgz" | sha512sum -c -
    tar xzf "solr-$v.tgz" "solr-$v/bin/install_solr_service.sh" --strip-components=2
    bash ./install_solr_service.sh "solr-$v.tgz"
fi
systemctl enable --now solr
if [[ ! -f /var/solr/data/homestead/core.properties ]]; then
    sudo -Hu solr /opt/solr/bin/solr create -c homestead
fi
