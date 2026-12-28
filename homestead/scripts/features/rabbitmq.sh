#!/usr/bin/env bash
set -euo pipefail
extensions=()
while read -r v; do extensions+=("php$v-amqp"); done < /etc/homestead/php-versions
apt-get install -y rabbitmq-server "${extensions[@]}"
systemctl enable --now rabbitmq-server
rabbitmq-plugins enable rabbitmq_management
if ! rabbitmqctl -q list_users | awk '{print $1}' | grep -Fxq homestead; then
    rabbitmqctl add_user homestead secret
fi
rabbitmqctl set_user_tags homestead administrator
rabbitmqctl set_permissions -p / homestead '.*' '.*' '.*'
rabbitmqctl set_topic_permissions -p / homestead '.*' '.*' '.*'
