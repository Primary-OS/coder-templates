#!/bin/bash
set -e

# Lovelace environment setup — runs after Docker-in-Docker is ready.
# Waits for Docker, clones the repo if needed, then delegates to cloud-setup.sh.

echo "=== Initializing Lovelace Environment ==="

# Wait for Docker to be available (init-docker-in-docker should have started it)
TRIES=0
until docker info > /dev/null 2>&1; do
  TRIES=$((TRIES + 1))
  if [ "$TRIES" -ge 60 ]; then
    echo "ERROR: Docker not available after 60s, cannot proceed"
    exit 1
  fi
  sleep 1
done

# Find the Lovelace repo
REPO_DIR="$HOME/Lovelace"
if [ ! -d "$REPO_DIR" ]; then
  REPO_DIR="$HOME/repos/Lovelace"
fi

if [ ! -d "$REPO_DIR" ]; then
  echo "Lovelace repo not found, skipping cloud setup"
  echo "Clone the repo first, then run: cd ~/Lovelace && bash scripts/cloud-setup.sh"
  exit 0
fi

cd "$REPO_DIR"

# Run the cloud setup script
if [ -f scripts/cloud-setup.sh ]; then
  echo "Running cloud-setup.sh..."
  export CLAUDE_PROJECT_DIR="$REPO_DIR"
  bash scripts/cloud-setup.sh
else
  echo "scripts/cloud-setup.sh not found, skipping"
  echo "Run manually: cd $REPO_DIR && bash scripts/cloud-setup.sh"
fi

echo "=== Lovelace environment ready ==="
