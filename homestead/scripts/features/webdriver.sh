#!/usr/bin/env bash
set -euo pipefail
apt-get install -y xvfb chromium-browser chromium-chromedriver fonts-liberation imagemagick
chromedriver --version
