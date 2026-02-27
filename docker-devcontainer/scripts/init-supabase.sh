#!/bin/bash
set -e

# Start Supabase after Docker is ready.
# This script is designed to run as a coder_script after init-docker-in-docker.

echo "=== Starting Supabase ==="

# Wait for Docker to be available (init-docker-in-docker should have started it)
TRIES=0
until docker info > /dev/null 2>&1; do
  TRIES=$((TRIES + 1))
  if [ "$TRIES" -ge 60 ]; then
    echo "ERROR: Docker not available after 60s, cannot start Supabase"
    exit 1
  fi
  sleep 1
done

# Find the Lovelace repo (where supabase/config.toml lives)
REPO_DIR="$HOME/Lovelace"
if [ ! -d "$REPO_DIR" ]; then
  # Try repos subdirectory
  REPO_DIR="$HOME/repos/Lovelace"
fi

if [ ! -d "$REPO_DIR" ]; then
  echo "Lovelace repo not found, skipping Supabase start"
  echo "Clone the repo first, then run: cd ~/Lovelace && supabase start --ignore-health-check"
  exit 0
fi

cd "$REPO_DIR"

# Check if supabase is already running
if supabase status >/dev/null 2>&1; then
  echo "Supabase is already running"
  supabase status
  exit 0
fi

# Clean up any stale state from previous runs
supabase stop --all --no-backup 2>/dev/null || true

# Start Supabase
# --ignore-health-check: analytics/vector services are memory-hungry and often
#   fail health checks in constrained containers. This lets startup complete.
echo "Starting Supabase (this takes 5-15 min on first run with vfs storage)..."
supabase start --ignore-health-check 2>&1

echo "=== Supabase ready ==="
supabase status
