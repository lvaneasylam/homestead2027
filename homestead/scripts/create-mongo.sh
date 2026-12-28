#!/usr/bin/env bash
set -euo pipefail
[[ $1 =~ ^[[:alnum:]_-]+$ ]] || exit 2
mongosh "$1" --eval 'db.test.updateOne({_id:"homestead"},{$setOnInsert:{name:"db creation"}},{upsert:true})'
