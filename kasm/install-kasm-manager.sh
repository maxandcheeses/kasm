#!/usr/bin/env bash
# Installs Kasm DB role in kasm-db and the app role in kasm-manager (Docker-in-Docker),
# then prints the agent install command. Non-interactive; secrets kept in ./secrets.env.
#
#   MANAGER_IP=10.52.76.2 AGENT_IP=10.52.76.3 ./install-kasm-manager.sh
set -euo pipefail
cd "$(dirname "$0")"

KASM_VERSION=${KASM_VERSION:-1.19.0}
KASM_TAR=kasm_release_${KASM_VERSION}.tar.gz
KASM_URL=https://kasm-static-content.s3.amazonaws.com
MANAGER_IP=${MANAGER_IP:?set MANAGER_IP (address agents use to reach this manager)}
AGENT_IP=${AGENT_IP:-<AGENT_IP_ADDRESS>}
# kasm-db static IP from docker-compose.yaml (nested containers cannot resolve "kasm-db")

# Random alphanumeric string of exactly $1 chars. Loops because filtering random
# bytes to [A-Za-z0-9] keeps only ~1/4 of them; avoids SIGPIPE under pipefail.
gen() { local s=""; while [ ${#s} -lt "$1" ]; do s+=$(head -c 64 /dev/urandom | LC_ALL=C tr -dc A-Za-z0-9); done; printf '%s' "${s:0:$1}"; }

if [ ! -f secrets.env ]; then
    umask 077
    cat > secrets.env <<EOF
DB_PASSWORD=$(gen 32)
MANAGER_TOKEN=$(gen 32)
ADMIN_PASSWORD=$(gen 24)
USER_PASSWORD=$(gen 24)
EOF
fi
# shellcheck disable=SC1091
. ./secrets.env

fetch="cd /tmp && rm -rf kasm_release && curl -fsSO $KASM_URL/$KASM_TAR -fsSO $KASM_URL/$KASM_TAR.sha256sum && sha256sum --check $KASM_TAR.sha256sum && tar -xf $KASM_TAR"
common="--accept-eula --no-swap-check --ignore-dep-failures --skip-egress"

echo ">>> Installing DB role in kasm-db"
docker exec kasm-db bash -c "$fetch && bash kasm_release/install.sh --role db $common \
  --db-password '$DB_PASSWORD' --manager-token '$MANAGER_TOKEN' \
  --admin-password '$ADMIN_PASSWORD' --user-password '$USER_PASSWORD'"

echo ">>> Installing app role in kasm-manager"
docker exec kasm-manager bash -c "$fetch && bash kasm_release/install.sh --role app $common \
  --db-hostname 172.30.76.10 --db-password '$DB_PASSWORD'"

cat <<EOF

=== Kasm manager installed ===
Logins (also in $(pwd)/secrets.env):
  admin@kasm.local / $ADMIN_PASSWORD
  user@kasm.local  / $USER_PASSWORD

### Run on each agent VM:
cd /tmp && curl -fsSO $KASM_URL/$KASM_TAR -fsSO $KASM_URL/$KASM_TAR.sha256sum && sha256sum --check $KASM_TAR.sha256sum && tar -xf $KASM_TAR
sudo bash kasm_release/install.sh --role agent --accept-eula --public-hostname $AGENT_IP --manager-hostname $MANAGER_IP --manager-token '$MANAGER_TOKEN'
EOF
