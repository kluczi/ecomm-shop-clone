FROM nginx:1.27.4-alpine

LABEL org.opencontainers.image.source="https://github.com/kluczi/ecomm-shop-clone"
LABEL org.opencontainers.image.description="Nginx reverse proxy with SSL termination for Docker Swarm (BE_203185)"

ENV PS_SSL_DOMAIN=localhost \
    SSL_PORT=443 \
    PRESTASHOP_UPSTREAM=prestashop:80

RUN apk upgrade --no-cache && apk add --no-cache openssl

COPY default.conf /etc/nginx/templates/default.conf.template
COPY entrypoint.sh /entrypoint.sh

RUN sed -i 's/\r$//' /etc/nginx/templates/default.conf.template /entrypoint.sh \
    && chmod 644 /etc/nginx/templates/default.conf.template \
    && chmod 755 /entrypoint.sh

EXPOSE 80 443

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD wget -qO- --no-check-certificate https://127.0.0.1/nginx-health >/dev/null || exit 1

ENTRYPOINT ["/entrypoint.sh"]
