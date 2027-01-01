#!/bin/sh
set -eu

# Idempotent first-run initializer for PrestaShop 8.2.8 on Docker Swarm.
# Runs after secrets-entrypoint.sh (so DB_PASSWD / ADMIN_PASSWD / API key are loaded in memory)
# and before /tmp/docker_run.sh (Apache startup).

DB_SERVER="${DB_SERVER:-admin-mysql_db}"
DB_PORT="${DB_PORT:-3306}"
DB_NAME="${DB_NAME:-BE_203185}"
DB_USER="${DB_USER:-BE_203185}"
DB_PASSWD="${DB_PASSWD:-}"
DB_PREFIX="${DB_PREFIX:-ps_}"
PS_DOMAIN="${PS_DOMAIN:-localhost}"
PS_ENABLE_SSL="${PS_ENABLE_SSL:-1}"
SMTP_HOST="${SMTP_HOST:-mailpit}"
SMTP_PORT="${SMTP_PORT:-1025}"

ASSETS_RELEASE_BASE="${ASSETS_RELEASE_BASE:-https://github.com/kluczi/ecomm-shop-clone/releases/download/v2.0.0-assets}"
DB_DUMP_URL="${DB_DUMP_URL:-${ASSETS_RELEASE_BASE}/database.sql.gz}"
IMAGES_ARCHIVE_URL="${IMAGES_ARCHIVE_URL:-${ASSETS_RELEASE_BASE}/images.tar.gz}"
INIT_ENABLED="${INIT_ENABLED:-1}"
IMAGES_MARKER="/var/www/html/img/p/.domitek_images_initialized"

if [ "$INIT_ENABLED" = "1" ]; then
    if [ -z "$DB_PASSWD" ]; then
        echo "ERROR: [init-shop] INIT_ENABLED=1 but DB_PASSWD is empty. Provide DB_PASSWD_FILE or set INIT_ENABLED=0." >&2
        exit 1
    fi

    echo "==> [init-shop] Waiting for MySQL at ${DB_SERVER}:${DB_PORT}..."
    i=0
    until MYSQL_PWD="$DB_PASSWD" mysqladmin ping -h "$DB_SERVER" -P "$DB_PORT" -u "$DB_USER" --silent >/dev/null 2>&1; do
        i=$((i + 1))
        if [ "$i" -ge 30 ]; then
            echo "ERROR: [init-shop] Timed out waiting for MySQL at ${DB_SERVER}:${DB_PORT}." >&2
            exit 1
        fi
        sleep 2
    done

    # 1. Two-step database check
    TABLE_EXISTS="$(MYSQL_PWD="$DB_PASSWD" mysql -h "$DB_SERVER" -P "$DB_PORT" -u "$DB_USER" "$DB_NAME" -N -s -e \
        "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='${DB_NAME}' AND table_name='${DB_PREFIX}configuration';" 2>/dev/null || echo "0")"

    HAS_DATA="0"
    if [ "${TABLE_EXISTS:-0}" -gt 0 ] 2>/dev/null; then
        HAS_DATA="$(MYSQL_PWD="$DB_PASSWD" mysql -h "$DB_SERVER" -P "$DB_PORT" -u "$DB_USER" "$DB_NAME" -N -s -e \
            "SELECT COUNT(*) FROM \`${DB_PREFIX}configuration\`;" 2>/dev/null || echo "0")"
    fi

    if [ "${HAS_DATA:-0}" -eq 0 ] 2>/dev/null; then
        echo "==> [init-shop] Database '${DB_NAME}' is empty; downloading ${DB_DUMP_URL}..."
        curl -fsSL --retry 3 --retry-delay 2 "$DB_DUMP_URL" -o /tmp/init-db.sql.gz
        gunzip -t /tmp/init-db.sql.gz
        gunzip -f /tmp/init-db.sql.gz
        MYSQL_PWD="$DB_PASSWD" mysql -h "$DB_SERVER" -P "$DB_PORT" -u "$DB_USER" --default-character-set=utf8mb4 "$DB_NAME" < /tmp/init-db.sql
        rm -f /tmp/init-db.sql
        echo "==> [init-shop] Database import completed."
    else
        echo "==> [init-shop] Database '${DB_NAME}' already initialized (${HAS_DATA} configuration rows); skipping import."
    fi

    # 2. Extract product images only if initialization marker is missing
    mkdir -p /var/www/html/img/p /var/www/html/upload /var/www/html/download
    if [ ! -f "$IMAGES_MARKER" ]; then
        echo "==> [init-shop] Image marker missing; downloading and extracting ${IMAGES_ARCHIVE_URL}..."
        curl -fsSL --retry 3 --retry-delay 2 "$IMAGES_ARCHIVE_URL" -o /tmp/init-images.tar.gz
        tar -xzf /tmp/init-images.tar.gz -C /var/www/html/img
        rm -f /tmp/init-images.tar.gz
        touch "$IMAGES_MARKER"
        chown -R www-data:www-data /var/www/html/img/p
        echo "==> [init-shop] Product images extracted."
    else
        echo "==> [init-shop] Product images already initialized; skipping download."
    fi

    # 3. Generate /var/www/html/app/config/parameters.php safely via PHP
    echo "==> [init-shop] Generating app/config/parameters.php..."
    export DB_SERVER DB_PORT DB_NAME DB_USER DB_PASSWD DB_PREFIX SMTP_HOST SMTP_PORT PS_DOMAIN PS_ENABLE_SSL ADMIN_MAIL ADMIN_PASSWD PRESTASHOP_WEBSERVICE_KEY
    php <<'PHP'
<?php
$paramsFile = '/var/www/html/app/config/parameters.php';
$existing = is_file($paramsFile) ? (require $paramsFile) : [];
$prev = $existing['parameters'] ?? [];

$randHex = static function (int $bytes): string {
    return bin2hex(random_bytes($bytes));
};

if (!empty($prev['new_cookie_key'])) {
    $newCookieKey = $prev['new_cookie_key'];
} else {
    require_once '/var/www/html/vendor/autoload.php';
    $newCookieKey = \Defuse\Crypto\Key::createNewRandomKey()->saveToAsciiSafeString();
}

$config = [
    'parameters' => [
        'database_host' => getenv('DB_SERVER') ?: 'admin-mysql_db',
        'database_port' => getenv('DB_PORT') ?: '3306',
        'database_name' => getenv('DB_NAME') ?: 'BE_203185',
        'database_user' => getenv('DB_USER') ?: 'BE_203185',
        'database_password' => getenv('DB_PASSWD') ?: '',
        'database_prefix' => getenv('DB_PREFIX') ?: 'ps_',
        'database_engine' => 'InnoDB',
        'mailer_transport' => 'smtp',
        'mailer_host' => getenv('SMTP_HOST') ?: 'mailpit',
        'mailer_user' => null,
        'mailer_password' => null,
        'secret' => $prev['secret'] ?? $randHex(32),
        'ps_caching' => 'CacheMemcache',
        'ps_cache_enable' => false,
        'ps_creation_date' => $prev['ps_creation_date'] ?? date('Y-m-d'),
        'locale' => 'pl-PL',
        'use_debug_toolbar' => false,
        'cookie_key' => $prev['cookie_key'] ?? $randHex(32),
        'cookie_iv' => $prev['cookie_iv'] ?? $randHex(16),
        'new_cookie_key' => $newCookieKey,
    ],
];

if (!is_dir(dirname($paramsFile))) {
    mkdir(dirname($paramsFile), 0755, true);
}
file_put_contents($paramsFile, "<?php return " . var_export($config, true) . ";\n");
chown($paramsFile, 'www-data');
chgrp($paramsFile, 'www-data');
chmod($paramsFile, 0640);

// 4. Sync domain, SSL, and SMTP settings from environment variables
$dsn = sprintf(
    'mysql:host=%s;port=%s;dbname=%s;charset=utf8mb4',
    $config['parameters']['database_host'],
    $config['parameters']['database_port'],
    $config['parameters']['database_name']
);
$pdo = new PDO($dsn, $config['parameters']['database_user'], $config['parameters']['database_password'], [
    PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
]);
$prefix = $config['parameters']['database_prefix'];
$domain = getenv('PS_DOMAIN') ?: 'localhost';
$ssl = (getenv('PS_ENABLE_SSL') === '1' || getenv('PS_ENABLE_SSL') === 'true') ? '1' : '0';

$stmtUrl = $pdo->prepare("UPDATE `{$prefix}shop_url` SET domain = :d, domain_ssl = :d WHERE id_shop = 1");
$stmtUrl->execute([':d' => $domain]);

$upsert = static function (PDO $pdo, string $prefix, string $name, string $value): void {
    $upd = $pdo->prepare("UPDATE `{$prefix}configuration` SET value = :v, date_upd = NOW() WHERE name = :n");
    $upd->execute([':v' => $value, ':n' => $name]);
    if ($upd->rowCount() === 0) {
        $chk = $pdo->prepare("SELECT COUNT(*) FROM `{$prefix}configuration` WHERE name = :n");
        $chk->execute([':n' => $name]);
        if ((int)$chk->fetchColumn() === 0) {
            $ins = $pdo->prepare("INSERT INTO `{$prefix}configuration` (id_shop_group, id_shop, name, value, date_add, date_upd) VALUES (NULL, NULL, :n, :v, NOW(), NOW())");
            $ins->execute([':n' => $name, ':v' => $value]);
        }
    }
};

$upsert($pdo, $prefix, 'PS_SHOP_DOMAIN', $domain);
$upsert($pdo, $prefix, 'PS_SHOP_DOMAIN_SSL', $domain);
$upsert($pdo, $prefix, 'PS_SSL_ENABLED', $ssl);
$upsert($pdo, $prefix, 'PS_SSL_ENABLED_EVERYWHERE', $ssl);
$upsert($pdo, $prefix, 'PS_MAIL_METHOD', '2');
$upsert($pdo, $prefix, 'PS_MAIL_SERVER', getenv('SMTP_HOST') ?: 'mailpit');
$upsert($pdo, $prefix, 'PS_MAIL_SMTP_PORT', getenv('SMTP_PORT') ?: '1025');
$upsert($pdo, $prefix, 'PS_MAIL_SMTP_ENCRYPTION', 'off');

// 5. Inject admin credentials and webservice API key from Docker secrets at runtime
$adminPass = getenv('ADMIN_PASSWD') ?: '';
$adminMail = getenv('ADMIN_MAIL') ?: '';
if ($adminPass !== '') {
    $hash = password_hash($adminPass, PASSWORD_BCRYPT);
    if ($adminMail !== '') {
        $stmtEmp = $pdo->prepare("UPDATE `{$prefix}employee` SET email = :e, passwd = :p, active = 1 WHERE id_employee = 1");
        $stmtEmp->execute([':e' => $adminMail, ':p' => $hash]);
    } else {
        $stmtEmp = $pdo->prepare("UPDATE `{$prefix}employee` SET passwd = :p, active = 1 WHERE id_employee = 1");
        $stmtEmp->execute([':p' => $hash]);
    }
    echo "==> [init-shop] Admin credentials updated from secret.\n";
}

$wsKey = getenv('PRESTASHOP_WEBSERVICE_KEY') ?: '';
if ($wsKey !== '') {
    $chkWs = $pdo->query("SELECT COUNT(*) FROM `{$prefix}webservice_account` WHERE id_webservice_account = 1");
    if ((int)$chkWs->fetchColumn() > 0) {
        $stmtWs = $pdo->prepare("UPDATE `{$prefix}webservice_account` SET `key` = :k, active = 1 WHERE id_webservice_account = 1");
        $stmtWs->execute([':k' => $wsKey]);
    } else {
        $stmtWs = $pdo->prepare("INSERT INTO `{$prefix}webservice_account` (id_webservice_account, `key`, description, class_name, is_module, module_name, active) VALUES (1, :k, 'Runtime API key', 'WebserviceRequest', 0, NULL, 1)");
        $stmtWs->execute([':k' => $wsKey]);
    }
    echo "==> [init-shop] Webservice API key updated from secret.\n";
}

echo "==> [init-shop] Domain set to '{$domain}' (SSL={$ssl}), SMTP set to " . ($config['parameters']['mailer_host']) . "\n";
PHP

    # 5. Clear Symfony cache so domain/config changes take effect immediately
    rm -rf /var/www/html/var/cache/*
    mkdir -p /var/www/html/var/cache /var/www/html/var/logs
    chown -R www-data:www-data /var/www/html/var
fi

exec /tmp/docker_run.sh "$@"
