# syntax=docker/dockerfile:1

# ==============================================================================
# Stage 1: Prepare and sanitize custom storefront assets
# ==============================================================================
FROM alpine:3.21 AS assets

WORKDIR /staging

COPY shop/modules/domitekcookies ./modules/domitekcookies
COPY shop/modules/omnibus ./modules/omnibus
COPY shop/override/classes/Search.php ./override/classes/Search.php
COPY shop/themes/topmarket-child ./themes/topmarket-child
COPY deploy/search-index.php ./tools/search-index.php
COPY deploy/docker/secrets-entrypoint.sh ./bin/secrets-entrypoint.sh
COPY deploy/docker/init-shop.sh ./bin/init-shop.sh

# Remove generated metadata/dev leftovers, normalize CRLF line endings and file permissions
RUN find /staging \( -name 'config_*.xml' -o -name '*.pyc' -o -name '__pycache__' -o -name '.DS_Store' -o -name 'Thumbs.db' \) -exec rm -rf {} + \
    && find /staging -type f \( -name '*.php' -o -name '*.tpl' -o -name '*.css' -o -name '*.js' -o -name '*.yml' -o -name '*.yaml' -o -name '*.xml' -o -name '*.sh' \) -exec sed -i 's/\r$//' {} + \
    && find /staging -type d -exec chmod 755 {} + \
    && find /staging -type f -exec chmod 644 {} + \
    && chmod 755 /staging/bin/*.sh

# ==============================================================================
# Stage 2: Assemble PrestaShop 8.2.8 and strip install/dev/duplicate archives
# ==============================================================================
FROM prestashop/prestashop:8.2.8 AS builder

COPY --from=assets --chown=www-data:www-data /staging/modules/domitekcookies /var/www/html/modules/domitekcookies
COPY --from=assets --chown=www-data:www-data /staging/modules/omnibus /var/www/html/modules/omnibus
COPY --from=assets --chown=www-data:www-data /staging/override/classes/Search.php /var/www/html/override/classes/Search.php
COPY --from=assets --chown=www-data:www-data /staging/themes/topmarket-child /var/www/html/themes/topmarket-child
COPY --from=assets --chown=www-data:www-data /staging/tools/search-index.php /opt/domitek/search-index.php
COPY --from=assets /staging/bin/secrets-entrypoint.sh /usr/local/bin/secrets-entrypoint.sh
COPY --from=assets /staging/bin/init-shop.sh /usr/local/bin/init-shop.sh

# Remove duplicate files, install dirs, dev/compiler tools, and configure PHP/OPcache
RUN rm -rf \
        /tmp/data-ps \
        /var/www/html/install \
        /var/www/html/install-dev \
        /var/www/html/docs \
        /var/www/html/tests \
        /var/www/html/var/cache/* \
        /var/www/html/var/logs/* \
    && apt-get update \
    && apt-get upgrade -y --no-install-recommends \
    && apt-get purge -y --auto-remove autoconf dpkg-dev file g++ gcc libc-dev make pkg-config re2c \
    && rm -rf /var/lib/apt/lists/* /var/cache/apt/* /usr/src/* /usr/share/doc/* /usr/share/man/* /usr/share/info/* \
    && mkdir -p /var/www/html/var/cache /var/www/html/var/logs \
    && chown -R www-data:www-data /var/www/html/var /opt/domitek \
    && chmod 1777 /tmp \
    && printf '%s\n' \
        'display_errors=Off' \
        'log_errors=On' \
        'expose_php=Off' \
        'memory_limit=512M' \
        'upload_max_filesize=32M' \
        'post_max_size=32M' \
        'opcache.enable=1' \
        'opcache.memory_consumption=192' \
        'opcache.interned_strings_buffer=16' \
        'opcache.max_accelerated_files=20000' \
        'opcache.validate_timestamps=0' \
        > /usr/local/etc/php/conf.d/99-domitek-prod.ini

# ==============================================================================
# Stage 3: Clean flattened runtime image
# ==============================================================================
FROM scratch AS runtime

LABEL org.opencontainers.image.source="https://github.com/kluczi/ecomm-shop-clone"
LABEL org.opencontainers.image.description="PrestaShop 8.2.8 custom storefront image (BE_203185)"

COPY --from=builder / /

ENV PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    PHP_INI_DIR=/usr/local/etc/php \
    APACHE_CONFDIR=/etc/apache2 \
    APACHE_ENVVARS=/etc/apache2/envvars \
    PHP_VERSION=8.1.34 \
    PS_VERSION=8.2.8 \
    DB_PORT=3306 \
    DB_PREFIX=ps_ \
    PS_LANGUAGE=pl \
    PS_COUNTRY=PL \
    PS_ALL_LANGUAGES=0 \
    PS_INSTALL_AUTO=0 \
    PS_ERASE_DB=0 \
    PS_INSTALL_DB=0 \
    PS_DEV_MODE=0 \
    PS_HOST_MODE=0 \
    PS_DEMO_MODE=0 \
    PS_ENABLE_SSL=0 \
    PS_HANDLE_DYNAMIC_DOMAIN=0 \
    PS_FOLDER_ADMIN=admin \
    PS_FOLDER_INSTALL=install

WORKDIR /var/www/html

EXPOSE 80

HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
    CMD curl -fsS http://127.0.0.1/ >/dev/null || exit 1

ENTRYPOINT ["/usr/local/bin/secrets-entrypoint.sh"]
CMD ["/usr/local/bin/init-shop.sh"]
