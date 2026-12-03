# Kasm Docker in Docker

Kasm doesn't make it easy to install the Kasm DB and the Kasm manager on one machine without an agent.
This repo follows the [multi-server install](https://docs.kasm.com/docs/tutorials/install/multi-server-install), but uses Docker containers as the "servers" (Docker in Docker). That lets the DB and manager roles share one small host, such as a Proxmox LXC, while sessions run on separate agent VMs.

Tested with **Kasm Workspaces 1.19.0** on a Debian 13 LXC (unprivileged, `nesting=1,keyctl=1`) with Docker 29.

I only use browsers with Kasm, so RDP/VNC isn't accounted for in this setup.

## Table of Contents

- [Features](#features)
- [Installation](#installation)
- [Notes](#notes)

## Features

- Docker in Docker base image (`kasm-dind:trixie`, Debian 13)
- Runs the database in one DinD container (`kasm-db` → `kasm_db`)
- Runs the Kasm management containers in a separate DinD container (`kasm-manager` → `kasm_proxy`, `kasm_api`, `kasm_manager`)
- Container data persists across reboots and when the DinD containers are destroyed
- Non-interactive install: passwords and the manager token are generated once and stored in `kasm/secrets.env`

## Installation

1. Install Docker on your host.
2. Clone the repository:
    ```bash
    git clone https://github.com/maxandcheeses/kasm.git
    ```
3. Build the image and bring up the containers:
    ```bash
    (cd kasm && docker compose up -d --build)
    ```
4. Install Kasm in the containers. `MANAGER_IP` is the address agents use to reach this host. `AGENT_IP` is optional and only fills in the printed agent command.
    ```bash
    (cd kasm && MANAGER_IP=10.52.76.2 AGENT_IP=10.52.76.3 ./install-kasm-manager.sh)
    ```
    The admin/user logins are printed at the end and kept in `kasm/secrets.env`.
5. Install the Kasm agent on each VM using the command printed in step 4.
6. Enable the agent. New agents register **disabled**: go to Admin → Infrastructure → Agents and enable it.
7. Add workspaces. No default images are seeded: go to Admin → Workspaces → Registry.
8. Optional: set up a reverse proxy. https://docs.kasm.com/docs/how-to/reverse-proxy

## Notes

- **No systemd in DinD.** The 1.19 installer starts services with `systemctl` whenever the binary exists. The Dockerfile `dpkg-divert`s `/usr/bin/systemctl`, so the installer falls back to `/opt/kasm/current/bin/start`. After that, the containers come back through their `restart: unless-stopped` policies.
- **Static DB IP.** Containers nested inside `kasm-manager` can't resolve `kasm-db` through Docker's embedded DNS. `kasm-db` is therefore pinned to `172.30.76.10` on `kasm-network`, and the app role uses that IP. Change the subnet in `docker-compose.yaml` and `install-kasm-manager.sh` together if it clashes with your network.
- **No Redis.** Kasm 1.19 dropped Redis, so there's no `--redis-password` anymore.
- **HTTPS-only egress.** apt uses the HTTPS Debian mirrors and IPv4, so the build works where outbound port 80 is blocked.
- **Agents on Ubuntu cloud images.** The slim cloud kernel lacks `videodev`, so the agent's v4l2loopback (webcam) step fails. Install `linux-modules-extra-$(uname -r)` first, or pass `--skip-v4l2loopback`.
- **Don't edit Kasm settings in the database directly.** Setting values are encrypted, and a plaintext value crashes `kasm_api`. Use the admin UI.
- **Upgrading.** Set `KASM_VERSION` when running the install script. For an existing install, follow Kasm's upgrade docs inside each DinD container.
