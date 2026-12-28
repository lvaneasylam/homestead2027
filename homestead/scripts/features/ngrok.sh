#!/usr/bin/env bash
set -euo pipefail
curl -fsSL https://ngrok-agent.s3.amazonaws.com/ngrok.asc | gpg --batch --yes --dearmor -o /etc/apt/keyrings/ngrok.gpg
echo 'deb [signed-by=/etc/apt/keyrings/ngrok.gpg] https://ngrok-agent.s3.amazonaws.com buster main' > /etc/apt/sources.list.d/ngrok.list
apt-get update --error-on=any
apt-get install -y ngrok
