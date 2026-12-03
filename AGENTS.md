# AGENTS.md

Guidance for AI coding agents working in this repository.

## What this repo is

A Docker-in-Docker (DinD) wrapper for a **Kasm Workspaces multi-server install** where the DB role and the app (manager) role share one host. Each role runs in its own privileged DinD container, and the Kasm installer runs *inside* those containers. Session agents are separate VMs and are not managed here.

```
host (e.g. Proxmox LXC, Docker 29)
├── kasm-db       (DinD, 172.30.76.10)  → kasm_db (Postgres :5432)
└── kasm-manager  (DinD, 172.30.76.11)  → kasm_proxy (:443), kasm_api, kasm_manager
                     ▲ host publishes 443
agent VM(s)  ── install.sh --role agent --manager-hostname <host IP>
```

## Files

| Path | Purpose |
|---|---|
| `kasm/Dockerfile` | DinD base image `kasm-dind:trixie` (Debian 13 + Docker CE) |
| `kasm/docker-compose.yaml` | The two DinD containers, bind-mounted data dirs, static IPs |
| `kasm/install-kasm-manager.sh` | Non-interactive install of the db + app roles; prints the agent command |
| `kasm/restart.sh` | `docker compose down && up -d` |
| `kasm/secrets.env` | **Generated at install, git-ignored.** DB password, manager token, admin/user passwords |
| `kasm/*-opt/`, `kasm/*-docker-data/` | Persistent `/opt/kasm` and `/var/lib/docker` of each DinD container (git-ignored) |

## Invariants: don't break these

1. **Never commit `kasm/secrets.env`** or any generated password or token. Don't print secrets in logs, commit messages or PR text.
2. **`systemctl` must stay diverted** in the image (`dpkg-divert --local --rename --add /usr/bin/systemctl`). The Kasm 1.19 installer uses systemd if the binary exists, and fails in DinD because PID 1 isn't systemd.
3. **The app role must reach the DB by IP**, not by the name `kasm-db`. Containers nested inside `kasm-manager` use Docker's embedded DNS (127.0.0.11), which can't see the outer compose network. If you change the subnet or IP, update **both** `docker-compose.yaml` and `--db-hostname` in `install-kasm-manager.sh`.
4. **Keep apt on HTTPS + IPv4** in the Dockerfile. Some deployments block outbound port 80 and have no IPv6 route. The first `apt-get` bootstraps `ca-certificates` with `Verify-Peer=false`; that's safe because apt still verifies signed Release files.
5. **Pass `--skip-egress`** for the db and app roles. The egress network plugin is only relevant on agents.
6. The install script must stay **non-interactive and idempotent about secrets**. It only creates `secrets.env` if it doesn't exist, so a rerun reuses the same credentials. `gen()` must return exactly the requested length; don't "simplify" it back to a single `head | tr | head` pipe, which silently yields short secrets.
7. **Never write Kasm `settings` values with raw SQL.** The `settings.value` column is AES-encrypted (`StringEncryptedType`, keyed on `installation.installation_id` plus a static suffix). Writing plaintext makes `kasm_api` crash-loop with `ValueError: The length of the provided data is not a multiple of the block length`. Change settings in the admin UI or API. If you must script it, encrypt with the image's own `sqlalchemy_utils` the way Kasm's alembic migrations do (`encrypt_data()` in `/src/database/migration/alembic/versions/*.py`).

## Kasm version notes

- Current target: **1.19.0** (`KASM_VERSION` in the install script). Tarballs come from `https://kasm-static-content.s3.amazonaws.com/kasm_release_<ver>.tar.gz`, with a `.sha256sum` that is always checked.
- 1.19 removed Redis, so there is no `--redis-password`. `-N` now means `--skip-connection-test`, not "no swap check"; use `--no-swap-check`.
- Check flags against `bash kasm_release/install.sh --help` from the exact release before changing install commands. They change between versions.
- New agents register **disabled**, and no default workspace images are seeded. Both are done in the admin UI.
- The `--manager-token` passed to the db role ends up in the agent template config, but the DB seeds its own random manager token. Already-registered agents authenticate with their client certificate. To rotate the token, change it in Admin → Settings (so it's stored encrypted), then update `manager.token` in each agent's `/opt/kasm/current/conf/app/agent/agent.app.config.yaml` and `secrets.env`.

## Testing a change

There's no CI. Verify on a disposable host:

```bash
cd kasm
docker compose down && sudo rm -rf db-opt db-docker-data manager-opt manager-docker-data   # fresh state; destroys data
docker compose up -d --build
MANAGER_IP=<host ip> ./install-kasm-manager.sh
docker exec kasm-db docker ps          # kasm_db healthy
docker exec kasm-manager docker ps     # kasm_api / kasm_manager healthy (allow ~1 min)
curl -sk -o /dev/null -w '%{http_code}\n' https://<host ip>/api/__healthcheck   # expect 200
```

Then install an agent with the printed command, enable it in the UI, and launch a workspace. Also reboot the host and confirm everything comes back without intervention.

## Style

- Bash: `set -euo pipefail`, quote variables, keep the scripts readable. Comment the *why* for any workaround.
- Keep the README's Notes section in sync when you add or remove a workaround.
