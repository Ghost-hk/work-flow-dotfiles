#!/usr/bin/env bash
#
# Back up existing configs and activate stow symlinks.
# Run this once on a machine where the configs already exist as regular files
# (e.g., if they were copied into the repo before stow was set up).
#
# Safe to run multiple times — already-symlinked files are skipped.

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[0;33m'
BOLD='\033[1m'
NC='\033[0m'

section() { echo ""; echo -e "${BLUE}${BOLD}── $1 ──${NC}"; }
ok()      { echo -e "  ${GREEN}✓${NC} $1"; }
skip()    { echo -e "  ${YELLOW}○${NC} $1"; }
err()     { echo -e "  ${RED}✗${NC} $1" >&2; }

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
TIMESTAMP="$(date +%Y%m%d%H%M%S)"

# Files/dirs managed by the home/ stow package
TARGETS=(
    "$HOME/.zshrc"
    "$HOME/.config/tmux"
    "$HOME/.config/tmuxinator"
    "$HOME/.config/ghostty"
    "$HOME/.local/bin/tmux-sessionizer"
    "$HOME/work/ports.json"
    "$HOME/work/ports.md"
)

section "Preflight"

if ! command -v stow &>/dev/null; then
    err "stow not installed. Install with: sudo apt install stow"
    exit 1
fi
ok "stow available"

if [[ ! -d "$REPO_DIR/home" ]]; then
    err "Expected $REPO_DIR/home to exist"
    exit 1
fi
ok "Repo structure looks good"

# ── Backup ────────────────────────────────────────────────

section "Backing up existing configs"

for target in "${TARGETS[@]}"; do
    if [[ -L "$target" ]]; then
        skip "$target already symlinked — leaving alone"
    elif [[ -e "$target" ]]; then
        backup="${target}.bak-${TIMESTAMP}"
        mv "$target" "$backup"
        ok "Backed up $target -> $backup"
    else
        skip "$target does not exist — nothing to back up"
    fi
done

# Ensure parent directories exist (so stow can create symlinks into them)
mkdir -p "$HOME/.config"
mkdir -p "$HOME/.local/bin"
mkdir -p "$HOME/work"

# ── Stow ──────────────────────────────────────────────────

section "Running stow"

cd "$REPO_DIR"
stow -t "$HOME" home
ok "stow completed"

# ── Verify ────────────────────────────────────────────────

section "Verifying symlinks"

for target in "${TARGETS[@]}"; do
    if [[ -L "$target" ]]; then
        ok "$target -> $(readlink "$target")"
    else
        err "$target is not a symlink (stow may have skipped it)"
    fi
done

echo ""
echo -e "${GREEN}${BOLD}Done.${NC}"
echo ""
echo "  Your configs are now symlinked to the repo."
echo "  Edits to ~/.zshrc, tmux.conf, etc. will appear in git status."
echo ""
echo "  Backups were saved with suffix .bak-${TIMESTAMP}"
echo "  To restore a backup: mv <file>.bak-${TIMESTAMP} <file>"
echo ""
echo "  To remove symlinks later: cd $REPO_DIR && stow -D -t ~ home"
