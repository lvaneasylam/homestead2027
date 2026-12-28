#!/usr/bin/env bash
set -euo pipefail
mc mb --ignore-existing "homestead/$1"
mc anonymous set "$2" "homestead/$1"
