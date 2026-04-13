#!/usr/bin/env bash
set -e

# ── Colors ────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m'

ok() {
    echo -e "  ${GREEN}✓${NC} $1"
}

err() {
    echo -e "  ${RED}✗${NC} $1" >&2
}

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

# ── Preflight ─────────────────────────────────────────────

if [[ "$EUID" -ne 0 ]]; then
    err "This script must be run as root. Run with: sudo $0"
    exit 1
fi

if [[ -z "${SUDO_USER:-}" ]]; then
    err "Could not determine the real user. Run with sudo (not su)."
    exit 1
fi

if ! command -v mkcert &>/dev/null; then
    err "mkcert is not installed. Run install.sh first."
    exit 1
fi

# ── Create cert directory ─────────────────────────────────

mkdir -p /etc/caddy/certs
ok "Cert directory /etc/caddy/certs exists"

# ── Get user's CAROOT ─────────────────────────────────────

CAROOT="$(sudo -u "$SUDO_USER" -H mkcert -CAROOT)"

if [[ ! -f "$CAROOT/rootCA.pem" ]]; then
    err "No rootCA found at $CAROOT. Run 'mkcert -install' as $SUDO_USER first."
    exit 1
fi
ok "Using CA from $CAROOT"

# ── Extract domains from Caddyfile ────────────────────────

CADDYFILE="$REPO_DIR/system/caddy/Caddyfile"

if [[ ! -f "$CADDYFILE" ]]; then
    err "Caddyfile not found at $CADDYFILE"
    exit 1
fi

# Extract all .test domain names from the Caddyfile (lines like "domain.test {")
mapfile -t DOMAINS < <(grep -oP '^[a-z0-9.-]+\.test' "$CADDYFILE" | sort -u)

if [[ ${#DOMAINS[@]} -eq 0 ]]; then
    err "No .test domains found in Caddyfile"
    exit 1
fi

echo "  Domains: ${DOMAINS[*]}"

# ── Generate certificates ─────────────────────────────────

CAROOT="$CAROOT" mkcert \
    -cert-file /etc/caddy/certs/dev-cert.pem \
    -key-file /etc/caddy/certs/dev-cert-key.pem \
    "${DOMAINS[@]}"

# Cert file: world-readable is fine (public). Key file: restrict to root + caddy group.
chmod 644 /etc/caddy/certs/dev-cert.pem
chmod 640 /etc/caddy/certs/dev-cert-key.pem
# Ensure caddy group owns the key (caddy user reads the key via its group)
if getent group caddy >/dev/null; then
    chgrp caddy /etc/caddy/certs/dev-cert-key.pem
fi
ok "Certificates generated (cert 644, key 640 root:caddy)"

# ── Ensure user CA is installed ───────────────────────────

sudo -u "$SUDO_USER" -H mkcert -install 2>/dev/null || true
ok "User CA trust store updated"

# ── Print CA location ────────────────────────────────────

echo ""
echo "  Root CA for client trust setup:"
echo "    $CAROOT/rootCA.pem"
echo ""
echo "  To trust on a client machine, copy this file and install it:"
echo "    scp $(hostname):$CAROOT/rootCA.pem /tmp/linux-rootCA.pem"
echo ""
