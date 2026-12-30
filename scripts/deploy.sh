#!/usr/bin/env bash
set -euo pipefail

# Repeatable deployment script for Docker Swarm stack.
# Secrets must already exist as Docker secrets.
#
# Required env var:
#   SSH_TARGET   e.g. <user>@<swarm-manager-host> (or alias from ~/.ssh/config)
# Optional env var:
#   SSH_BASTION  e.g. <user>@<bastion-host> (used with ssh -J / scp ProxyJump)
#
# Default mode - rolling image update (no local compose file needed; pass one or both tags):
#   SSH_TARGET=... SSH_BASTION=... PRESTASHOP_TAG=sha-abc1234 ./scripts/deploy.sh
#   SSH_TARGET=... SSH_BASTION=... NGINX_TAG=sha-abc1234 ./scripts/deploy.sh
#
# Full deploy (verifies secrets, creates dirs, uploads compose.swarm.yaml, deploys stack):
#   SSH_TARGET=... SSH_BASTION=... PRESTASHOP_TAG=sha-abc1234 NGINX_TAG=sha-abc1234 ./scripts/deploy.sh --full-deploy
#
# Preview commands without touching the cluster:
#   SSH_TARGET=... PRESTASHOP_TAG=sha-abc1234 ./scripts/deploy.sh --dry-run

FULL_DEPLOY=0
DRY_RUN=0

for arg in "$@"; do
    case "$arg" in
        --full-deploy) FULL_DEPLOY=1 ;;
        --dry-run) DRY_RUN=1 ;;
        -h|--help)
            sed -n '4,20p' "$0"
            exit 0
            ;;
        *)
            echo "ERROR: Unknown argument: ${arg}" >&2
            exit 1
            ;;
    esac
done

SSH_TARGET="${SSH_TARGET:-}"
SSH_BASTION="${SSH_BASTION:-}"
STACK_NAME="${STACK_NAME:-BE_203185}"
REMOTE_BASE="/opt/storage/actina15-20/block-storage/students/projects/students-swarm-services"
REMOTE_DIR="${REMOTE_DIR:-${REMOTE_BASE}/${STACK_NAME}}"
COMPOSE_FILE="${COMPOSE_FILE:-deploy/compose.swarm.yaml}"
REGISTRY_PREFIX="${REGISTRY_PREFIX:-ghcr.io/kluczi/ecomm-shop-clone}"

PRESTASHOP_TAG="${PRESTASHOP_TAG:-}"
NGINX_TAG="${NGINX_TAG:-}"

PS_DOMAIN="${PS_DOMAIN:-student-swarm01.maas:20318}"
PS_SSL_DOMAIN="${PS_SSL_DOMAIN:-student-swarm01.maas}"
DB_NAME="${DB_NAME:-${STACK_NAME}}"
DB_USER="${DB_USER:-${STACK_NAME}}"
PS_FOLDER_ADMIN="${PS_FOLDER_ADMIN:-panel-be203185}"
ADMIN_MAIL="${ADMIN_MAIL:-admin@domitek.local}"

if [ -z "$SSH_TARGET" ]; then
    echo "ERROR: SSH_TARGET must be set (e.g. <user>@<swarm-manager-host> or an ~/.ssh/config alias)." >&2
    exit 1
fi

validate_tag() {
    local name="$1"
    local val="$2"
    if [ -z "$val" ]; then
        return 0
    fi
    if [ "$val" = "latest" ]; then
        echo "ERROR: ${name} cannot be 'latest' (Etap 2 W1 requires an explicit version or commit SHA tag)." >&2
        exit 1
    fi
    case "$val" in
        *[[:space:]]*)
            echo "ERROR: ${name} must not contain whitespace." >&2
            exit 1
            ;;
    esac
}

run_cmd() {
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "[DRY-RUN] $*"
    else
        "$@"
    fi
}

run_ssh() {
    if [ -n "$SSH_BASTION" ]; then
        run_cmd ssh -J "$SSH_BASTION" "$SSH_TARGET" "$@"
    else
        run_cmd ssh "$SSH_TARGET" "$@"
    fi
}

run_scp() {
    local src="$1"
    local dst="$2"
    if [ -n "$SSH_BASTION" ]; then
        run_cmd scp -o "ProxyJump=${SSH_BASTION}" "$src" "${SSH_TARGET}:${dst}"
    else
        run_cmd scp "$src" "${SSH_TARGET}:${dst}"
    fi
}

validate_tag "PRESTASHOP_TAG" "$PRESTASHOP_TAG"
validate_tag "NGINX_TAG" "$NGINX_TAG"

if [ "$FULL_DEPLOY" -eq 0 ]; then
    if [ -z "$PRESTASHOP_TAG" ] && [ -z "$NGINX_TAG" ]; then
        echo "ERROR: Set PRESTASHOP_TAG and/or NGINX_TAG for rolling update (or pass --full-deploy)." >&2
        exit 1
    fi

    UPDATE_CMD=""
    if [ -n "$PRESTASHOP_TAG" ]; then
        img="${REGISTRY_PREFIX}-prestashop:${PRESTASHOP_TAG}"
        UPDATE_CMD="docker service update --image '${img}' '${STACK_NAME}_prestashop'"
    fi
    if [ -n "$NGINX_TAG" ]; then
        img="${REGISTRY_PREFIX}-nginx:${NGINX_TAG}"
        if [ -n "$UPDATE_CMD" ]; then
            UPDATE_CMD="${UPDATE_CMD} && "
        fi
        UPDATE_CMD="${UPDATE_CMD}docker service update --image '${img}' '${STACK_NAME}_nginx'"
    fi
    UPDATE_CMD="${UPDATE_CMD} && docker stack services '${STACK_NAME}'"

    echo "==> Rolling update for stack ${STACK_NAME} on ${SSH_TARGET}"
    run_ssh "$UPDATE_CMD"
    exit 0
fi

# Full stack deploy
if [ -z "$PRESTASHOP_TAG" ] || [ -z "$NGINX_TAG" ]; then
    echo "ERROR: --full-deploy requires both PRESTASHOP_TAG and NGINX_TAG." >&2
    exit 1
fi

if [ ! -f "$COMPOSE_FILE" ]; then
    echo "ERROR: Compose file not found: ${COMPOSE_FILE}" >&2
    exit 1
fi

REQUIRED_SECRETS="${STACK_NAME}_db_password ${STACK_NAME}_admin_password ${STACK_NAME}_webservice_key"

echo "==> Checking Docker secrets and preparing directories on ${SSH_TARGET}"
PREP_CMD="for s in ${REQUIRED_SECRETS}; do docker secret inspect \"\$s\" >/dev/null 2>&1 || { echo \"ERROR: Missing Docker secret: \$s\" >&2; exit 1; }; done && mkdir -p '${REMOTE_DIR}/data/img' '${REMOTE_DIR}/data/upload' '${REMOTE_DIR}/data/download' && echo 'Secrets and dirs OK'"
run_ssh "$PREP_CMD"

echo "==> Uploading ${COMPOSE_FILE} to ${SSH_TARGET}:${REMOTE_DIR}/compose.swarm.yaml"
run_scp "$COMPOSE_FILE" "${REMOTE_DIR}/compose.swarm.yaml"

echo "==> Deploying stack ${STACK_NAME} (PS_DOMAIN=${PS_DOMAIN}, PRESTASHOP_TAG=${PRESTASHOP_TAG}, NGINX_TAG=${NGINX_TAG})"
DEPLOY_CMD="cd '${REMOTE_DIR}' && \
PRESTASHOP_TAG='${PRESTASHOP_TAG}' \
NGINX_TAG='${NGINX_TAG}' \
PS_DOMAIN='${PS_DOMAIN}' \
PS_SSL_DOMAIN='${PS_SSL_DOMAIN}' \
DB_NAME='${DB_NAME}' \
DB_USER='${DB_USER}' \
PS_FOLDER_ADMIN='${PS_FOLDER_ADMIN}' \
ADMIN_MAIL='${ADMIN_MAIL}' \
docker stack deploy -c compose.swarm.yaml '${STACK_NAME}' && \
docker stack services '${STACK_NAME}'"
run_ssh "$DEPLOY_CMD"
