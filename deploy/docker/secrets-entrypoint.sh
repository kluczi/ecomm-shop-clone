#!/bin/sh
set -eu

# Load secret values from *_FILE environment variables
load_secret_env() {
    var_name="$1"
    file_var_name="${var_name}_FILE"

    eval "val=\${$var_name:-}"
    eval "file_path=\${$file_var_name:-}"

    if [ -n "$val" ] && [ -n "$file_path" ]; then
        echo "ERROR: Both ${var_name} and ${file_var_name} are set; set only one." >&2
        exit 1
    fi

    if [ -n "$file_path" ]; then
        if [ ! -r "$file_path" ]; then
            echo "ERROR: Secret file '${file_path}' referenced by ${file_var_name} does not exist or is not readable." >&2
            exit 1
        fi
        secret_value="$(cat "$file_path")"
        if [ -z "$secret_value" ]; then
            echo "ERROR: Secret file '${file_path}' referenced by ${file_var_name} is empty." >&2
            exit 1
        fi
        export "${var_name}=${secret_value}"
        unset "$file_var_name"
    fi
}

load_secret_env "DB_PASSWD"
load_secret_env "ADMIN_PASSWD"
load_secret_env "PRESTASHOP_WEBSERVICE_KEY"
load_secret_env "SMTP_PASSWORD"

exec docker-php-entrypoint "$@"
