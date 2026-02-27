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

# Clone the Lovelace repo if not already present
# This runs as a coder_script (parallel to startup_script), so we clone here
# rather than relying on the agent startup_script which may not have finished.
REPO_DIR="$HOME/repos/Lovelace"
mkdir -p "$HOME/repos"
if [ ! -d "$REPO_DIR" ]; then
  echo "Cloning Lovelace repo..."
  git clone https://github.com/Primary-OS/Lovelace.git "$REPO_DIR"
fi

# Symlink for convenience
if [ ! -e "$HOME/Lovelace" ]; then
  ln -s "$REPO_DIR" "$HOME/Lovelace"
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
