#!/usr/bin/env bash
set -e

# ── Colors ────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m'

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

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

# ── Preflight ─────────────────────────────────────────────

section "Preflight checks"

if [[ "$EUID" -ne 0 ]]; then
    err "This script must be run as root. Run with: sudo $0"
    exit 1
fi
ok "Running as root"

# ── Tailscale IP ──────────────────────────────────────────

section "Getting Tailscale IP"

if ! command -v tailscale &>/dev/null; then
    err "Tailscale is not installed. Run install.sh first."
    exit 1
fi

TAILSCALE_IP="$(tailscale ip -4 2>/dev/null | head -1)" || true

if [[ -z "$TAILSCALE_IP" ]]; then
    err "Could not get Tailscale IP. Is Tailscale authenticated?"
    echo "  Run: sudo tailscale up"
    exit 1
fi
ok "Tailscale IP: $TAILSCALE_IP"

# ── Caddy config ─────────────────────────────────────────

section "Installing Caddy configuration"

TIMESTAMP="$(date +%Y%m%d%H%M%S)"

if [[ -f /etc/caddy/Caddyfile ]]; then
    if ! diff -q "$REPO_DIR/system/caddy/Caddyfile" /etc/caddy/Caddyfile &>/dev/null; then
        cp /etc/caddy/Caddyfile "/etc/caddy/Caddyfile.bak-${TIMESTAMP}"
        ok "Backed up existing Caddyfile"
    fi
fi

cp "$REPO_DIR/system/caddy/Caddyfile" /etc/caddy/Caddyfile
ok "Caddyfile installed to /etc/caddy/Caddyfile"

# ── SSH hardening ─────────────────────────────────────────

section "Installing SSH hardening config"

mkdir -p /etc/ssh/sshd_config.d

# Backup existing hardened.conf if it differs
if [[ -f /etc/ssh/sshd_config.d/hardened.conf ]]; then
    tmp="$(mktemp)"
    sed "s/TAILSCALE_IP/${TAILSCALE_IP}/g" \
        "$REPO_DIR/system/ssh/hardened.conf" > "$tmp"
    if ! diff -q "$tmp" /etc/ssh/sshd_config.d/hardened.conf &>/dev/null; then
        cp /etc/ssh/sshd_config.d/hardened.conf \
            "/etc/ssh/sshd_config.d/hardened.conf.bak-${TIMESTAMP}"
        ok "Backed up existing hardened.conf"
    fi
    rm -f "$tmp"
fi

sed "s/TAILSCALE_IP/${TAILSCALE_IP}/g" \
    "$REPO_DIR/system/ssh/hardened.conf" \
    > /etc/ssh/sshd_config.d/hardened.conf

ok "SSH hardened config installed (ListenAddress $TAILSCALE_IP)"

# ── Regenerate certs ──────────────────────────────────────

section "Regenerating TLS certificates"

"$SCRIPT_DIR/regenerate-certs.sh"

# ── Restart services ──────────────────────────────────────

section "Restarting services"

systemctl daemon-reload
ok "systemd daemon reloaded"

systemctl restart caddy
ok "Caddy restarted"

if systemctl list-units --type=socket | grep -q ssh.socket; then
    systemctl restart ssh.socket
    ok "ssh.socket restarted"
fi

systemctl restart ssh || systemctl restart sshd || true
ok "SSH service restarted"

# ── /etc/hosts entries ────────────────────────────────────

section "Required /etc/hosts entries"

echo ""
echo "  Add these lines to /etc/hosts if not already present:"
echo ""

# Extract all .test domains from Caddyfile
grep -oP '^[a-z0-9.-]+\.test' "$REPO_DIR/system/caddy/Caddyfile" | sort -u | while read -r domain; do
    echo "  127.0.0.1  $domain"
done

# ── Done ──────────────────────────────────────────────────

echo ""
echo -e "${GREEN}${BOLD}System setup complete!${NC}"
echo ""
echo "  Caddy is serving HTTPS for .test domains."
echo "  SSH is locked to Tailscale interface ($TAILSCALE_IP)."
echo "  Remember to add /etc/hosts entries shown above."
echo ""
