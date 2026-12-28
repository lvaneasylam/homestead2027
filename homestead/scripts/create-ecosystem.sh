#!/usr/bin/env bash
set -euo pipefail
[[ $1 =~ ^[[:alnum:]_.-]+$ ]] || exit 2
install -d -o vagrant -g vagrant /home/vagrant/ecosystem
jq -n --arg name "$1" --arg script "$2" --arg args "$3" --arg cwd "$4" \
    '{name:$name,script:$script,args:$args,cwd:$cwd}' > "/home/vagrant/ecosystem/$1.json"
