#!/usr/bin/env bash
set -euo pipefail
# Only remove links and files managed by this provisioner.
manifest=/etc/homestead/sites
if [[ -f $manifest ]]; then
    while read -r name; do
        [[ $name =~ ^[[:alnum:]_.-]+$ && $name != .* ]] || exit 2
        for dir in sites-available sites-enabled; do
            rm -f "/etc/nginx/$dir/$name" "/etc/apache2/$dir/$name.conf" "/etc/apache2/$dir/$name-ssl.conf"
        done
    done < "$manifest"
fi
rm -f /etc/nginx/sites-enabled/default
printf '%s\n' "$@" | sed '/^$/d' > "$manifest"
