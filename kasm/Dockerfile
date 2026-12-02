FROM debian:trixie

# Use HTTPS mirrors (outbound port 80 may be blocked) and IPv4 only.
# ca-certificates is not in the base image yet, so it is bootstrapped once
# without TLS peer verification; apt still verifies the signed Release files.
RUN echo 'Acquire::ForceIPv4 "true";' > /etc/apt/apt.conf.d/99force-ipv4 && \
    sed -i 's#http://#https://#g' /etc/apt/sources.list.d/debian.sources && \
    apt-get -o Acquire::https::Verify-Peer=false update && \
    apt-get -o Acquire::https::Verify-Peer=false install -y ca-certificates && \
    apt-get update && apt-get install -y \
    curl \
    gnupg \
    lsb-release \
    sudo \
    dnsutils \
    iproute2 \
    iptables \
    net-tools \
    iputils-ping \
    netcat-traditional \
    procps

# Docker CE (Kasm 1.19 needs Docker >= 28.5.2)
RUN curl -fsSL https://download.docker.com/linux/debian/gpg | gpg --dearmor -o /usr/share/keyrings/docker-archive-keyring.gpg && \
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/debian trixie stable" > /etc/apt/sources.list.d/docker.list && \
    apt-get update && \
    apt-get install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin && \
    apt-get clean && rm -rf /var/lib/apt/lists/*

# No systemd in this container: hide systemctl so the Kasm installer falls back
# to /opt/kasm/current/bin/start (containers then restart via their restart policy).
RUN dpkg-divert --local --rename --add /usr/bin/systemctl

# Start the Docker daemon
CMD ["/bin/sh", "-c", "rm -f /var/run/docker.pid && exec dockerd"]
