#!/usr/bin/env bash
set -euo pipefail
sudo -Hu vagrant php8.6 /usr/local/bin/composer211 global require --no-interaction --no-plugins --no-scripts wp-cli/wp-cli-bundle
