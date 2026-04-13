#!/usr/bin/env bash
set -e

# ── Colors ────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m' # No Color

section() {
    echo ""
    echo -e "${BLUE}${BOLD}── $1 ──${NC}"
}

ok() {
    echo -e "  ${GREEN}✓${NC} $1"
}

err() {
    echo -e "  ${RED}✗${NC} $1" >&2
}

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
TIMESTAMP="$(date +%Y%m%d%H%M%S)"

# ── Preflight checks ─────────────────────────────────────

section "Preflight checks"

if [[ "$(uname)" != "Linux" ]]; then
    err "This script is for Linux only."
    if [[ "$(uname)" == "Darwin" ]]; then
        echo "  Use docs/client-setup.md instead."
    fi
    exit 1
fi
ok "Running on Linux"

if [[ "$EUID" -eq 0 ]]; then
    err "Do not run this script as root. Run as your normal user (sudo will be used when needed)."
    exit 1
fi
ok "Running as non-root user ($USER)"

# ── apt packages ──────────────────────────────────────────

install_apt_packages() {
    section "Installing apt packages"
    sudo apt-get update -qq
    sudo apt-get install -y -qq \
        tmux stow tmuxinator fzf mosh openssh-server \
        libnss3-tools curl git zsh
    ok "apt packages installed"
}

# ── Caddy ─────────────────────────────────────────────────

install_caddy() {
    section "Installing Caddy"
    if command -v caddy &>/dev/null; then
        ok "Caddy already installed ($(caddy version))"
        return
    fi
    sudo apt-get install -y -qq debian-keyring debian-archive-keyring apt-transport-https
    sudo rm -f /usr/share/keyrings/caddy-stable-archive-keyring.gpg
    curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' \
        | sudo gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg 2>/dev/null
    curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' \
        | sudo tee /etc/apt/sources.list.d/caddy-stable.list >/dev/null
    sudo apt-get update -qq
    sudo apt-get install -y -qq caddy
    ok "Caddy installed"
}

# ── mkcert ────────────────────────────────────────────────

install_mkcert() {
    section "Installing mkcert"
    if command -v mkcert &>/dev/null; then
        ok "mkcert already installed ($(mkcert --version 2>&1 || true))"
    else
        local arch
        arch="$(dpkg --print-architecture)"
        local mkcert_url="https://github.com/FiloSottile/mkcert/releases/latest/download/mkcert-v1.4.4-linux-${arch}"
        sudo curl -fsSL "$mkcert_url" -o /usr/local/bin/mkcert
        sudo chmod +x /usr/local/bin/mkcert
        ok "mkcert installed to /usr/local/bin/mkcert"
    fi
    # Install local CA (as current user)
    mkcert -install
    ok "mkcert local CA installed"
}

# ── Tailscale ─────────────────────────────────────────────

install_tailscale() {
    section "Installing Tailscale"
    if command -v tailscale &>/dev/null; then
        ok "Tailscale already installed"
        return
    fi
    curl -fsSL https://tailscale.com/install.sh | sh
    ok "Tailscale installed"
}

# ── oh-my-posh ────────────────────────────────────────────

install_ohmyposh() {
    section "Installing oh-my-posh"
    if command -v oh-my-posh &>/dev/null; then
        ok "oh-my-posh already installed"
    else
        sudo mkdir -p /usr/local/bin
        curl -s https://ohmyposh.dev/install.sh | sudo bash -s -- -d /usr/local/bin
        ok "oh-my-posh installed"
    fi

    # Ensure theme file exists
    local theme_dir="$HOME/.poshthemes"
    local theme_file="$theme_dir/catppuccin_frappe.omp.json"
    mkdir -p "$theme_dir"
    if [[ -f "$theme_file" ]]; then
        ok "catppuccin_frappe theme already present"
    else
        curl -fsSL -o "$theme_file" \
            "https://raw.githubusercontent.com/JanDeDobbeleer/oh-my-posh/main/themes/catppuccin_frappe.omp.json"
        ok "catppuccin_frappe theme installed to $theme_file"
    fi
}

# ── oh-my-zsh ────────────────────────────────────────────

install_ohmyzsh() {
    section "Installing oh-my-zsh"
    if [[ -d "$HOME/.oh-my-zsh" ]]; then
        ok "oh-my-zsh already installed"
    else
        RUNZSH=no CHSH=no sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
        ok "oh-my-zsh installed"
    fi

    # zsh-autosuggestions
    local ZSH_CUSTOM="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"
    if [[ -d "$ZSH_CUSTOM/plugins/zsh-autosuggestions" ]]; then
        ok "zsh-autosuggestions already installed"
    else
        git clone https://github.com/zsh-users/zsh-autosuggestions "$ZSH_CUSTOM/plugins/zsh-autosuggestions"
        ok "zsh-autosuggestions installed"
    fi

    # zsh-syntax-highlighting
    if [[ -d "$ZSH_CUSTOM/plugins/zsh-syntax-highlighting" ]]; then
        ok "zsh-syntax-highlighting already installed"
    else
        git clone https://github.com/zsh-users/zsh-syntax-highlighting "$ZSH_CUSTOM/plugins/zsh-syntax-highlighting"
        ok "zsh-syntax-highlighting installed"
    fi
}

# ── TPM ───────────────────────────────────────────────────

install_tpm() {
    section "Installing TPM (Tmux Plugin Manager)"
    if [[ -d "$HOME/.tmux/plugins/tpm" ]]; then
        ok "TPM already installed"
    else
        git clone https://github.com/tmux-plugins/tpm "$HOME/.tmux/plugins/tpm"
        ok "TPM installed"
    fi
}

# ── Backup & Stow ────────────────────────────────────────

backup_and_stow() {
    section "Backing up existing configs & running stow"

    local targets=(
        "$HOME/.zshrc"
        "$HOME/.config/tmux"
        "$HOME/.config/tmuxinator"
        "$HOME/.config/ghostty"
        "$HOME/work/ports.json"
        "$HOME/work/ports.md"
        "$HOME/.local/bin/tmux-sessionizer"
    )

    for target in "${targets[@]}"; do
        if [[ -e "$target" && ! -L "$target" ]]; then
            local backup="${target}.bak-${TIMESTAMP}"
            mv "$target" "$backup"
            ok "Backed up $target -> $backup"
        fi
    done

    # Ensure parent directories exist
    mkdir -p "$HOME/.config"
    mkdir -p "$HOME/.local/bin"
    mkdir -p "$HOME/work"

    cd "$REPO_DIR"
    stow -t "$HOME" home
    ok "stow completed (home -> $HOME)"
}

# ── Run all steps ─────────────────────────────────────────

install_apt_packages
install_caddy
install_mkcert
install_tailscale
install_ohmyposh
install_ohmyzsh
install_tpm
backup_and_stow

# ── Next steps ────────────────────────────────────────────

section "Setup complete! Next steps"

echo ""
echo -e "${BOLD}1.${NC} Authenticate Tailscale:"
echo "     sudo tailscale up"
echo ""
echo -e "${BOLD}2.${NC} Run system setup (as root):"
echo "     sudo $REPO_DIR/scripts/setup-system.sh"
echo ""
echo -e "${BOLD}3.${NC} Open tmux and install plugins:"
echo "     tmux"
echo "     Press prefix + I  (Ctrl-d then Shift-i)"
echo ""
echo -e "${BOLD}4.${NC} Add these entries to /etc/hosts:"

# Parse ports.json for .test domains
if command -v python3 &>/dev/null; then
    python3 -c "
import json, sys
with open('$REPO_DIR/home/work/ports.json') as f:
    data = json.load(f)
for project, info in data.items():
    domain = info.get('domain', '')
    if domain:
        print(f'     127.0.0.1  {domain}')
"
elif command -v jq &>/dev/null; then
    jq -r '.[].domain // empty' "$REPO_DIR/home/work/ports.json" | while read -r domain; do
        echo "     127.0.0.1  $domain"
    done
fi
# Also print subdomains from Caddyfile
grep -oP '^[a-z0-9.-]+\.test' "$REPO_DIR/system/caddy/Caddyfile" | sort -u | while read -r domain; do
    # Skip if already printed (it's a base domain from ports.json)
    if ! python3 -c "
import json
with open('$REPO_DIR/home/work/ports.json') as f:
    data = json.load(f)
domains = [info.get('domain','') for info in data.values()]
exit(0 if '$domain' in domains else 1)
" 2>/dev/null; then
        echo "     127.0.0.1  $domain"
    fi
done

echo ""
echo -e "${BOLD}5.${NC} From your client machine, push your SSH public key:"
echo "     ssh-copy-id $USER@<workstation-tailscale-hostname>"
echo "     (or manually append to ~/.ssh/authorized_keys)"
echo ""
echo -e "${BOLD}6.${NC} Change sudo password if using a shared/default one:"
echo "     sudo passwd $USER"
echo ""
