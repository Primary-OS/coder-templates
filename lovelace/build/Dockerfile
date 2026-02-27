FROM codercom/enterprise-node:ubuntu

USER root

# System packages (tmux is required by Overmind)
RUN apt-get update && apt-get install -y \
    build-essential \
    python3 \
    python3-pip \
    python3-venv \
    unzip \
    jq \
    tmux \
    apparmor-utils \
    && rm -rf /var/lib/apt/lists/*

# Install Supabase CLI
RUN ARCH=$(dpkg --print-architecture) && \
    VERSION=$(curl -fsSL https://api.github.com/repos/supabase/cli/releases/latest | jq -r .tag_name) && \
    curl -fsSL "https://github.com/supabase/cli/releases/download/${VERSION}/supabase_${VERSION#v}_linux_${ARCH}.deb" -o /tmp/supabase.deb && \
    dpkg -i /tmp/supabase.deb && \
    rm /tmp/supabase.deb

# Install GitHub CLI (remove stale yarn repo from base image first)
RUN rm -f /etc/apt/sources.list.d/yarn.list && \
    curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | tee /etc/apt/sources.list.d/github-cli.list > /dev/null \
    && apt-get update && apt-get install -y gh \
    && rm -rf /var/lib/apt/lists/*

# Install Claude Code and typescript-language-server globally
RUN npm install -g @anthropic-ai/claude-code typescript typescript-language-server

# Clone Ralph
RUN git clone https://github.com/snarktank/ralph.git /opt/ralph \
    && chmod +x /opt/ralph/ralph.sh

# Pre-clone plugin marketplaces
RUN git clone https://github.com/anthropics/claude-plugins-official.git /opt/claude-plugins/claude-plugins-official \
    && git clone https://github.com/obra/superpowers-marketplace.git /opt/claude-plugins/superpowers-marketplace \
    && git clone https://github.com/snarktank/ralph.git /opt/claude-plugins/ralph-marketplace

# Pre-configure Docker daemon for vfs (overlay2 doesn't work in nested containers)
RUN mkdir -p /etc/docker && \
    echo '{"storage-driver": "vfs"}' > /etc/docker/daemon.json

USER coder
WORKDIR /home/coder
