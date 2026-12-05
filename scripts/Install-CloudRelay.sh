#!/usr/bin/env bash
set -euo pipefail

address=${1:-}
if [[ $EUID -ne 0 || ! $address =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
    echo "Run: sudo bash Install-CloudRelay.sh PUBLIC_IPV4"
    exit 1
fi
IFS=. read -r a b c d <<< "$address"
for octet in "$a" "$b" "$c" "$d"; do
    if (( 10#$octet > 255 )); then
        echo 'Provide a valid public IPv4 address.'
        exit 1
    fi
done

source_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
app=/opt/balkan-relay
tls=/etc/balkan-relay
umask 077
install -d -m 0755 "$app"
install -d -m 0700 "$tls"
install -m 0755 "$source_dir/balkan-relay.x86_64" "$app/balkan-relay.x86_64"
install -m 0644 "$source_dir/balkan-relay.pck" "$app/balkan-relay.pck"

if [[ ! -s $tls/ca.pem || ! -s $tls/ca.key ]]; then
    openssl req -x509 -newkey rsa:2048 -nodes -days 1825 -sha256 \
        -subj '/CN=Balkan Urban Legends Playtest CA' \
        -addext 'basicConstraints=critical,CA:TRUE,pathlen:0' \
        -addext 'keyUsage=critical,keyCertSign,cRLSign' \
        -keyout "$tls/ca.key" -out "$tls/ca.pem"
fi
if [[ ! -s $tls/relay-key.pem ]] ||
    ! openssl x509 -in "$tls/relay-cert.pem" -checkend 604800 -noout >/dev/null 2>&1 ||
    ! openssl verify -CAfile "$tls/ca.pem" -verify_ip "$address" "$tls/relay-cert.pem" >/dev/null 2>&1; then
    openssl req -new -newkey rsa:2048 -nodes -sha256 -subj "/CN=$address" \
        -keyout "$tls/relay-key.pem" -out "$tls/relay.csr"
    openssl x509 -req -in "$tls/relay.csr" -CA "$tls/ca.pem" -CAkey "$tls/ca.key" \
        -CAcreateserial -days 365 -sha256 \
        -extfile <(printf 'subjectAltName=IP:%s\nbasicConstraints=critical,CA:FALSE\nextendedKeyUsage=serverAuth\n' "$address") \
        -out "$tls/relay-cert.pem"
fi
install -m 0644 "$tls/ca.pem" "$source_dir/relay-ca.pem"

cat > /etc/systemd/system/balkan-relay.service <<'UNIT'
[Unit]
Description=Balkan Urban Legends room-code relay
After=network-online.target
Wants=network-online.target

[Service]
DynamicUser=yes
StateDirectory=balkan-relay
Environment=XDG_DATA_HOME=/var/lib/balkan-relay
WorkingDirectory=/opt/balkan-relay
LoadCredential=cert:/etc/balkan-relay/relay-cert.pem
LoadCredential=key:/etc/balkan-relay/relay-key.pem
ExecStart=/opt/balkan-relay/balkan-relay.x86_64 --headless -- --bind=0.0.0.0 --relay-port=24842 --cert=%d/cert --key=%d/key
Restart=on-failure
RestartSec=2

[Install]
WantedBy=multi-user.target
UNIT
chmod 0644 /etc/systemd/system/balkan-relay.service
systemctl daemon-reload
systemctl enable balkan-relay
systemctl restart balkan-relay
systemctl is-active --quiet balkan-relay
echo "Relay configured for UDP 24842. Use $source_dir/relay-ca.pem in the Windows playtest package."
