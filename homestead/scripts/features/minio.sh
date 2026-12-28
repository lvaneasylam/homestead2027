#!/usr/bin/env bash
set -euo pipefail
arch=$(dpkg --print-architecture)
for item in server/minio client/mc; do
    name=${item#*/}
    url="https://dl.min.io/$item/release/linux-$arch/$name"
    if [[ ! -x /usr/local/bin/$name ]]; then
        curl -fsSL "$url" -o "/tmp/$name"
        digest=$(curl -fsSL "$url.sha256sum" | awk '{print $1}')
        printf '%s  /tmp/%s\n' "$digest" "$name" | sha256sum -c -
        install -m 0755 "/tmp/$name" "/usr/local/bin/$name"
    fi
done
id minio-user >/dev/null 2>&1 || useradd -r -s /usr/sbin/nologin minio-user
install -d -o minio-user -g minio-user /usr/local/share/minio
cat > /etc/systemd/system/minio.service <<'UNIT'
[Unit]
Description=Homestead MinIO
After=network.target
[Service]
User=minio-user
Environment=MINIO_ROOT_USER=homestead MINIO_ROOT_PASSWORD=secretkey
ExecStart=/usr/local/bin/minio server --address 127.0.0.1:9600 --console-address 127.0.0.1:9601 /usr/local/share/minio
[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable --now minio
curl --retry 8 --retry-connrefused -fsS http://127.0.0.1:9600/minio/health/live
mc alias set homestead http://127.0.0.1:9600 homestead secretkey
