#!/bin/sh
set -e

SSL_DIR="/etc/nginx/ssl"
SSL_DOMAIN="${PS_SSL_DOMAIN:-localhost}"
SSL_PORT="${SSL_PORT:-443}"
PRESTASHOP_UPSTREAM="${PRESTASHOP_UPSTREAM:-prestashop:80}"

if [ "$SSL_PORT" = "443" ]; then
    SSL_PORT_SUFFIX=""
else
    SSL_PORT_SUFFIX=":${SSL_PORT}"
fi

# Priority:
# 1. Docker secrets
# 2. Existing certificate files in /etc/nginx/ssl
# 3. Auto-generated self-signed certificate for PS_SSL_DOMAIN
if [ -f /run/secrets/ssl_cert ] && [ -f /run/secrets/ssl_key ]; then
    SSL_CERT_PATH="/run/secrets/ssl_cert"
    SSL_KEY_PATH="/run/secrets/ssl_key"
else
    SSL_CERT_PATH="${SSL_DIR}/localhost.crt"
    SSL_KEY_PATH="${SSL_DIR}/localhost.key"

    if [ ! -f "$SSL_CERT_PATH" ] || [ ! -f "$SSL_KEY_PATH" ]; then
        mkdir -p "$SSL_DIR"
        case "$SSL_DOMAIN" in
            localhost|127.0.0.1)
                SAN="DNS:localhost,IP:127.0.0.1"
                ;;
            *[!0-9.]*)
                SAN="DNS:${SSL_DOMAIN},DNS:localhost,IP:127.0.0.1"
                ;;
            *)
                SAN="IP:${SSL_DOMAIN},DNS:localhost,IP:127.0.0.1"
                ;;
        esac
        openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
            -keyout "$SSL_KEY_PATH" \
            -out "$SSL_CERT_PATH" \
            -subj "/CN=${SSL_DOMAIN}" \
            -addext "subjectAltName=${SAN}"
        chmod 600 "$SSL_KEY_PATH"
        chmod 644 "$SSL_CERT_PATH"
        echo "==> Certyfikat SSL wygenerowany dla ${SSL_DOMAIN} (${SAN})."
    fi
fi

export SSL_CERT_PATH SSL_KEY_PATH SSL_PORT SSL_PORT_SUFFIX PRESTASHOP_UPSTREAM
envsubst '${SSL_CERT_PATH} ${SSL_KEY_PATH} ${SSL_PORT} ${SSL_PORT_SUFFIX} ${PRESTASHOP_UPSTREAM}' \
    < /etc/nginx/templates/default.conf.template \
    > /etc/nginx/conf.d/default.conf

nginx -t

exec nginx -g "daemon off;"
