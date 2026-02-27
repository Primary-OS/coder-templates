#!/bin/bash
set -e

# Docker-in-Docker setup for sandboxed container environments.
#
# Two problems to solve:
# 1. overlay2 doesn't work nested — we pre-configure vfs via daemon.json
# 2. AppArmor blocks unshare (needed for image layer extraction) — we
#    relax it before starting dockerd

echo "=== Initializing Docker-in-Docker ==="

# --- AppArmor workaround ---
# In sandboxed containers, AppArmor restricts unprivileged user namespaces
# and the sysctl is read-only. Docker's layer extraction calls unshare and
# gets denied. Relax AppArmor before starting Docker.
if command -v aa-status &>/dev/null; then
  echo "Relaxing AppArmor profiles..."
  # Put all profiles in complain mode (logs but doesn't block)
  sudo aa-complain /etc/apparmor.d/* 2>/dev/null || true
  # Also try to unload docker-specific profiles entirely
  sudo apparmor_parser -R /etc/apparmor.d/docker-default 2>/dev/null || true
  find /etc/apparmor.d -name '*docker*' -exec sudo apparmor_parser -R {} \; 2>/dev/null || true
else
  echo "AppArmor utils not found, skipping (may already be unconfined)"
fi

# --- Network workaround for host.docker.internal ---
if [ "${CODER_AGENT_URL#*host.docker.internal}" != "$CODER_AGENT_URL" ]; then
  echo "host.docker.internal URL detected, setting up network forwarding..."

  echo 1 | sudo tee /proc/sys/net/ipv4/ip_forward >/dev/null
  sudo iptables -t nat -A POSTROUTING -j MASQUERADE

  host_ip=$(getent hosts host.docker.internal | awk '{print $1}')
  echo "Host IP: $host_ip"

  port="${CODER_AGENT_URL##*:}"
  port="${port%%/*}"
  case "$port" in
  [0-9]*)
    sudo iptables -t nat -A PREROUTING -p tcp --dport "$port" -j DNAT --to-destination "$host_ip:$port"
    echo "Forwarded port $port to $host_ip"
    ;;
  *)
    sudo iptables -t nat -A PREROUTING -p tcp --dport 80 -j DNAT --to-destination "$host_ip:80"
    sudo iptables -t nat -A PREROUTING -p tcp --dport 443 -j DNAT --to-destination "$host_ip:443"
    echo "Forwarded default ports 80/443 to $host_ip"
    ;;
  esac
fi

# --- Start Docker ---
# daemon.json already configures vfs storage driver (baked into image)
echo "Starting Docker daemon..."
sudo service docker start

# Wait for Docker to be ready
TRIES=0
until docker info > /dev/null 2>&1; do
  TRIES=$((TRIES + 1))
  if [ "$TRIES" -ge 30 ]; then
    echo "ERROR: Docker daemon failed to start after 30s"
    echo "--- dockerd logs ---"
    sudo journalctl -u docker --no-pager -n 30 2>/dev/null || cat /var/log/docker.log 2>/dev/null || true
    exit 1
  fi
  sleep 1
done

echo "Docker is ready ($(docker info 2>/dev/null | grep 'Storage Driver'))"

# --- Validate image pulls work ---
echo "Testing image pull..."
if docker pull hello-world >/dev/null 2>&1; then
  echo "Image pull OK"
  docker rmi hello-world >/dev/null 2>&1 || true
else
  echo "WARNING: Image pull failed. Check AppArmor/unshare status:"
  dmesg 2>/dev/null | grep -i -E "apparmor|denied|unshare" | tail -5 || true
fi

# --- DNS workaround for devcontainers ---
if [ "${CODER_AGENT_URL#*host.docker.internal}" != "$CODER_AGENT_URL" ]; then
  dns_ip=
  TRIES=0
  while [ -z "$dns_ip" ] && [ "$TRIES" -lt 15 ]; do
    dns_ip=$(hostname -I | awk '{print $2}')
    if [ -z "$dns_ip" ]; then
      TRIES=$((TRIES + 1))
      sleep 1
    fi
  done

  if [ -n "$dns_ip" ]; then
    echo "Setting up DNS on $dns_ip..."
    sudo apt-get update -y -qq >/dev/null 2>&1
    sudo apt-get install -y -qq dnsmasq >/dev/null 2>&1

    sudo tee /etc/dnsmasq.conf >/dev/null <<DNSEOF
no-hosts
address=/host.docker.internal/$dns_ip
resolv-file=/etc/resolv.conf
no-dhcp-interface=
bind-interfaces
listen-address=127.0.0.1,$dns_ip
DNSEOF

    sudo service dnsmasq restart
    sudo tee /etc/docker/daemon.json >/dev/null <<DJEOF
{"storage-driver": "vfs", "dns": ["$dns_ip"]}
DJEOF
    sudo service docker restart

    # Re-wait for Docker after restart
    until docker info > /dev/null 2>&1; do sleep 1; done
    echo "DNS configured for devcontainers"
  fi
fi

echo "=== Docker-in-Docker ready ==="
