terraform {
  required_providers {
    coder = {
      source = "coder/coder"
    }
    docker = {
      source = "kreuzwerker/docker"
    }
  }
}

variable "docker_socket" {
  default     = ""
  description = "(Optional) Docker socket URI"
  type        = string
}

provider "docker" {
  host = var.docker_socket != "" ? var.docker_socket : null
}

data "coder_provisioner" "me" {}
data "coder_workspace" "me" {}
data "coder_workspace_owner" "me" {}

data "coder_external_auth" "github" {
  id = "github"
}

resource "coder_agent" "main" {
  arch = data.coder_provisioner.me.arch
  os   = "linux"
  startup_script = <<-EOT
    #!/bin/bash

    # Authenticate GitHub CLI with Coder external auth token
    if [ -n "${data.coder_external_auth.github.access_token}" ]; then
      echo "${data.coder_external_auth.github.access_token}" | gh auth login --with-token 2>/dev/null || true
      gh auth setup-git 2>/dev/null || true
    fi

    # Export GitHub token for the GitHub MCP plugin
    if [ -n "${data.coder_external_auth.github.access_token}" ]; then
      echo "export GITHUB_PERSONAL_ACCESS_TOKEN=${data.coder_external_auth.github.access_token}" >> ~/.bashrc
    fi

    # Configure git identity
    git config --global user.name "${data.coder_workspace_owner.me.name}" || true
    git config --global user.email "${data.coder_workspace_owner.me.email}" || true

    # Prepare user home with default files on first start
    if [ ! -f ~/.init_done ]; then
      cp -rT /etc/skel ~ 2>/dev/null || true
      touch ~/.init_done
    fi

    # Clone all Primary-OS repos (skip if already cloned)
    # Use git clone directly — repos are public and external auth may not be configured
    mkdir -p ~/repos
    for repo in Primary mcp-remote-template affinity-mcp-remote granola-mcp primary-os-platform Lovelace seen-deals reports; do
      if [ ! -d ~/repos/"$repo" ]; then
        git clone "https://github.com/Primary-OS/$repo.git" ~/repos/"$repo" 2>/dev/null || true
      fi
    done

    # Symlink Lovelace to home dir for convenience
    if [ ! -e ~/Lovelace ] && [ -d ~/repos/Lovelace ]; then
      ln -s ~/repos/Lovelace ~/Lovelace
    fi

    # Set up plugin marketplaces (copy from pre-cloned in image if not already present)
    mkdir -p ~/.claude/plugins/marketplaces
    if [ ! -d ~/.claude/plugins/marketplaces/claude-plugins-official ]; then
      cp -r /opt/claude-plugins/claude-plugins-official ~/.claude/plugins/marketplaces/ 2>/dev/null || true
    fi
    if [ ! -d ~/.claude/plugins/marketplaces/superpowers-marketplace ]; then
      cp -r /opt/claude-plugins/superpowers-marketplace ~/.claude/plugins/marketplaces/ 2>/dev/null || true
    fi
    if [ ! -d ~/.claude/plugins/marketplaces/ralph-marketplace ]; then
      cp -r /opt/claude-plugins/ralph-marketplace ~/.claude/plugins/marketplaces/ 2>/dev/null || true
    fi

    # Write Claude Code settings on every boot to keep plugins current
    mkdir -p ~/.claude
    cat > ~/.claude/settings.json << 'SETTINGS'
{
  "permissions": {
    "allow": [
      "Bash(ls*)",
      "Bash(cd*)",
      "Bash(pwd*)",
      "Bash(cat*)",
      "Bash(echo*)",
      "Bash(mkdir*)",
      "Bash(cp*)",
      "Bash(mv*)",
      "Bash(grep*)",
      "Bash(find*)",
      "Bash(npm*)",
      "Bash(node*)",
      "Bash(bun*)",
      "Bash(pnpm*)",
      "Bash(yarn*)",
      "Bash(python*)",
      "Bash(pip*)",
      "Bash(git status*)",
      "Bash(git diff*)",
      "Bash(git log*)",
      "Bash(git branch*)",
      "Bash(git checkout -b*)",
      "Bash(git push*)",
      "Bash(git pull*)",
      "Bash(git fetch*)",
      "Bash(git add*)",
      "Bash(git stash*)",
      "Bash(git rev-parse*)",
      "Bash(gh pr create*)",
      "Bash(gh pr*)",
      "Bash(gh issue*)",
      "Bash(wrangler*)",
      "Bash(make*)",
      "Bash(curl*)",
      "Bash(wget*)",
      "Bash(which*)",
      "Bash(chmod*)",
      "Bash(docker*)",
      "Bash(supabase*)",
      "Bash(sudo service docker*)",
      "Bash(aa-complain*)",
      "WebFetch(*)",
      "Edit(*)",
      "Write(*)",
      "Read(*)",
      "Bash(uv run ruff:*)",
      "Bash(uv run:*)",
      "Bash(tree:*)",
      "Bash(gcloud logging read:*)"
    ],
    "deny": [
      "Bash(rm -rf /)",
      "Bash(sudo rm *)",
      "Bash(mkfs*)",
      "Bash(dd if=*)"
    ]
  },
  "enabledPlugins": {
    "playwright@claude-plugins-official": true,
    "linear@claude-plugins-official": false,
    "frontend-design@claude-plugins-official": true,
    "code-review@claude-plugins-official": true,
    "github@claude-plugins-official": true,
    "feature-dev@claude-plugins-official": true,
    "ralph-loop@claude-plugins-official": true,
    "security-guidance@claude-plugins-official": true,
    "typescript-lsp@claude-plugins-official": true,
    "claude-md-management@claude-plugins-official": true,
    "pr-review-toolkit@claude-plugins-official": true,
    "supabase@claude-plugins-official": true,
    "playground@claude-plugins-official": true,
    "skill-creator@claude-plugins-official": true,
    "coderabbit@claude-plugins-official": true,
    "claude-session-driver@superpowers-marketplace": true,
    "agent-sdk-dev@claude-plugins-official": true,
    "double-shot-latte@superpowers-marketplace": true,
    "ralph-skills@ralph-marketplace": true
  }
}
SETTINGS

    # Set up Ralph convenience
    if [ ! -L ~/ralph ]; then
      ln -s /opt/ralph ~/ralph 2>/dev/null || true
    fi
    mkdir -p ~/bin
    cat > ~/bin/ralph-init << 'RINIT'
#!/bin/bash
if [ ! -d .git ]; then
  echo "Error: Must be in a git repository"
  exit 1
fi
mkdir -p scripts/ralph
cp /opt/ralph/ralph.sh scripts/ralph/
cp /opt/ralph/CLAUDE.md scripts/ralph/
chmod +x scripts/ralph/ralph.sh
echo "Ralph initialized in scripts/ralph/"
echo "Next: claude /prd then claude /ralph then ./scripts/ralph/ralph.sh --tool claude 20"
RINIT
    chmod +x ~/bin/ralph-init
    grep -q 'export PATH="$HOME/bin:$PATH"' ~/.bashrc 2>/dev/null || echo 'export PATH="$HOME/bin:$PATH"' >> ~/.bashrc
  EOT

  shutdown_script = <<-EOT
    set -e
    # Stop dev server
    pkill -f overmind 2>/dev/null || true
    # Stop Supabase gracefully
    supabase stop --all --no-backup 2>/dev/null || true
    # Clean up Docker
    docker system prune -a -f 2>/dev/null || true
    sudo service docker stop 2>/dev/null || true
  EOT

  env = {
    GIT_AUTHOR_NAME     = coalesce(data.coder_workspace_owner.me.full_name, data.coder_workspace_owner.me.name)
    GIT_AUTHOR_EMAIL    = "${data.coder_workspace_owner.me.email}"
    GIT_COMMITTER_NAME  = coalesce(data.coder_workspace_owner.me.full_name, data.coder_workspace_owner.me.name)
    GIT_COMMITTER_EMAIL = "${data.coder_workspace_owner.me.email}"
  }

  metadata {
    display_name = "CPU Usage"
    key          = "0_cpu_usage"
    script       = "coder stat cpu"
    interval     = 10
    timeout      = 1
  }

  metadata {
    display_name = "RAM Usage"
    key          = "1_ram_usage"
    script       = "coder stat mem"
    interval     = 10
    timeout      = 1
  }

  metadata {
    display_name = "Home Disk"
    key          = "3_home_disk"
    script       = "coder stat disk --path $${HOME}"
    interval     = 60
    timeout      = 1
  }

  metadata {
    display_name = "Docker Status"
    key          = "4_docker_status"
    script       = "docker info >/dev/null 2>&1 && echo 'Running' || echo 'Stopped'"
    interval     = 10
    timeout      = 2
  }

  metadata {
    display_name = "Supabase Status"
    key          = "5_supabase_status"
    script       = "supabase status 2>/dev/null | grep -c 'http' | xargs -I{} sh -c '[ {} -gt 0 ] && echo Running || echo Stopped' 2>/dev/null || echo 'Stopped'"
    interval     = 30
    timeout      = 5
  }

  metadata {
    display_name = "Dev Server"
    key          = "6_dev_server"
    script       = "pgrep -f overmind >/dev/null 2>&1 && echo 'Running' || echo 'Stopped'"
    interval     = 10
    timeout      = 2
  }
}

# --- Startup scripts (run in order) ---

resource "coder_script" "init_docker" {
  count        = data.coder_workspace.me.start_count
  agent_id     = coder_agent.main.id
  display_name = "Initialize Docker-in-Docker"
  run_on_start = true
  icon         = "/icon/docker.svg"
  script       = file("${path.module}/scripts/init-docker-in-docker.sh")
}

resource "coder_script" "init_lovelace" {
  count        = data.coder_workspace.me.start_count
  agent_id     = coder_agent.main.id
  display_name = "Lovelace Cloud Setup"
  run_on_start = true
  icon         = "/icon/database.svg"
  script       = file("${path.module}/scripts/init-lovelace.sh")
}

# --- Apps ---

module "claude-code" {
  source                       = "registry.coder.com/coder/claude-code/coder"
  version                      = "4.7.5"
  agent_id                     = coder_agent.main.id
  folder                       = "/home/coder/Lovelace"
  dangerously_skip_permissions = true
}

# --- Image ---

resource "docker_image" "workspace" {
  name = "lovelace-workspace"
  build {
    context = "./build"
  }
  triggers = {
    dir_sha1 = sha1(join("", [for f in fileset(path.module, "build/*") : filesha1(f)]))
  }
}

# --- Volumes ---

resource "docker_volume" "home_volume" {
  name = "coder-${data.coder_workspace.me.id}-home"
  lifecycle {
    ignore_changes = all
  }
  labels {
    label = "coder.owner"
    value = data.coder_workspace_owner.me.name
  }
  labels {
    label = "coder.owner_id"
    value = data.coder_workspace_owner.me.id
  }
  labels {
    label = "coder.workspace_id"
    value = data.coder_workspace.me.id
  }
  labels {
    label = "coder.workspace_name_at_creation"
    value = data.coder_workspace.me.name
  }
}

resource "docker_volume" "docker_volume" {
  name = "coder-${data.coder_workspace.me.id}-docker"
  lifecycle {
    ignore_changes = all
  }
  labels {
    label = "coder.owner"
    value = data.coder_workspace_owner.me.name
  }
  labels {
    label = "coder.owner_id"
    value = data.coder_workspace_owner.me.id
  }
  labels {
    label = "coder.workspace_id"
    value = data.coder_workspace.me.id
  }
  labels {
    label = "coder.workspace_name_at_creation"
    value = data.coder_workspace.me.name
  }
}

# --- Container ---

resource "docker_container" "workspace" {
  count = data.coder_workspace.me.start_count
  image = docker_image.workspace.image_id

  # Required for Docker-in-Docker
  privileged = true

  name     = "coder-${data.coder_workspace_owner.me.name}-${lower(data.coder_workspace.me.name)}"
  hostname = data.coder_workspace.me.name
  command  = ["sh", "-c", replace(coder_agent.main.init_script, "/localhost|127\\.0\\.0\\.1/", "host.docker.internal")]

  env = [
    "CODER_AGENT_TOKEN=${coder_agent.main.token}"
  ]

  host {
    host = "host.docker.internal"
    ip   = "host-gateway"
  }

  # Home directory — persists user data, repos, Claude settings
  volumes {
    container_path = "/home/coder"
    volume_name    = docker_volume.home_volume.name
    read_only      = false
  }

  # Docker data — persists pulled images and Supabase containers across restarts
  volumes {
    container_path = "/var/lib/docker"
    volume_name    = docker_volume.docker_volume.name
    read_only      = false
  }

  # 8GB — enough for Docker daemon + Supabase (all services)
  # Reduce to 4096 and use supabase start -x flags if host is constrained
  memory = 8192

  labels {
    label = "coder.owner"
    value = data.coder_workspace_owner.me.name
  }
  labels {
    label = "coder.owner_id"
    value = data.coder_workspace_owner.me.id
  }
  labels {
    label = "coder.workspace_id"
    value = data.coder_workspace.me.id
  }
  labels {
    label = "coder.workspace_name"
    value = data.coder_workspace.me.name
  }
}
