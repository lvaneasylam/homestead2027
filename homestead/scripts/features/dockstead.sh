#!/usr/bin/env bash
set -euo pipefail
if [[ $(docker info --format '{{.Swarm.LocalNodeState}}') != active ]]; then
    docker swarm init --advertise-addr "${advertise_addr:?Provide the VM private IP}"
fi
