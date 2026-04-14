# Focus Mode Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a CLI tool (`focus`) that hard-blocks distracting websites for a fixed duration, replacing them with a motivational block page served by the existing Caddy instance.

**Architecture:** `/etc/hosts` entries redirect blocked domains to `127.0.0.1`. Caddy serves a static block page with countdown timer, random motivational images, and exercise CTAs. A background root process auto-cleans up when the timer expires. The hosts file is made immutable (`chattr +i`) so even root cannot edit it until the timer fires.

**Tech Stack:** Bash, HTML/CSS/JS (vanilla), Caddy v2.11, mkcert v1.4

---

## File Structure

```
All paths relative to ~/work-flow-dotfiles/ (stow root)

Create:
  home/.config/focus/sites.txt              — blocked domains, one per line
  home/.config/focus/ctas.txt               — exercise prompts, one per line
  home/.config/focus/block-page/.gitignore  — exclude runtime files from git
  home/.config/focus/block-page/index.html  — block page markup
  home/.config/focus/block-page/styles.css  — block page styles
  home/.config/focus/block-page/script.js   — countdown timer + random image/CTA
  home/.local/bin/focus                     — CLI script (bash)

Modify:
  system/caddy/Caddyfile                    — add focus route block

Runtime (not in git, created by the focus script):
  ~/.config/focus/images/                   — user-provided motivational images
  ~/.config/focus/block-page/session.json   — end timestamp for JS countdown
  ~/.config/focus/block-page/images.json    — image filename manifest
  ~/.config/focus/block-page/ctas.json      — exercise prompts for JS
  ~/.config/focus/block-page/images         — symlink to images dir
  ~/.config/focus/focus.pid                 — background timer PID
  ~/.config/focus/focus.end                 — session end unix timestamp
  ~/.config/focus/hosts.bak                 — hosts file backup
  ~/.config/focus/.timer.sh                 — generated cleanup script
```

---

### Task 1: Directory structure and config files

**Files:**
- Create: `home/.config/focus/sites.txt`
- Create: `home/.config/focus/ctas.txt`
- Create: `home/.config/focus/block-page/.gitignore`

- [ ] **Step 1: Create directory structure**

```bash
cd ~/work-flow-dotfiles
mkdir -p home/.config/focus/block-page
mkdir -p home/.local/bin
```

- [ ] **Step 2: Create sites.txt with v1 blocked domains**

Create `home/.config/focus/sites.txt`:

```
instagram.com
www.instagram.com
facebook.com
www.facebook.com
m.facebook.com
youtube.com
www.youtube.com
m.youtube.com
twitch.tv
www.twitch.tv
```

- [ ] **Step 3: Create ctas.txt with exercise prompts**

Create `home/.config/focus/ctas.txt`:

```
Do 5 pushups
Do 10 squats
Stretch for 30 seconds
Do 20 jumping jacks
Hold a plank for 15 seconds
Do 10 lunges
Touch your toes for 20 seconds
Do 5 burpees
Roll your shoulders 10 times
Stand up and walk around for 1 minute
```

- [ ] **Step 4: Create .gitignore for block-page runtime files**

Create `home/.config/focus/block-page/.gitignore`:

```
session.json
images.json
ctas.json
images
```

- [ ] **Step 5: Create the user images directory (not stowed)**

```bash
mkdir -p ~/.config/focus/images
```

- [ ] **Step 6: Stow the new files**

```bash
cd ~/work-flow-dotfiles
stow -v home
```

Expected: symlinks created at `~/.config/focus/sites.txt`, `~/.config/focus/ctas.txt`, `~/.config/focus/block-page/.gitignore`.

- [ ] **Step 7: Verify**

```bash
cat ~/.config/focus/sites.txt | head -3
cat ~/.config/focus/ctas.txt | head -3
ls -la ~/.config/focus/block-page/.gitignore
ls -d ~/.config/focus/images/
```

Expected: files readable, images directory exists.

- [ ] **Step 8: Commit**

```bash
cd ~/work-flow-dotfiles
git add home/.config/focus/sites.txt home/.config/focus/ctas.txt home/.config/focus/block-page/.gitignore
git commit -m "feat(focus): add config files and directory structure"
```

---

### Task 2: Block page (HTML/CSS/JS)

**Files:**
- Create: `home/.config/focus/block-page/index.html`
- Create: `home/.config/focus/block-page/styles.css`
- Create: `home/.config/focus/block-page/script.js`

- [ ] **Step 1: Create index.html**

Create `home/.config/focus/block-page/index.html`:

```html
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Focus Mode</title>
    <link rel="stylesheet" href="/styles.css">
</head>
<body>
    <div class="container">
        <div class="image-container" id="image-container">
            <img id="motivation-image" src="" alt="Stay focused">
        </div>
        <div class="timer" id="countdown">--:--</div>
        <div class="cta" id="cta-text"></div>
        <div class="message">Stay focused. You got this.</div>
    </div>
    <script src="/script.js"></script>
</body>
</html>
```

- [ ] **Step 2: Create styles.css**

Create `home/.config/focus/block-page/styles.css`:

```css
* {
    margin: 0;
    padding: 0;
    box-sizing: border-box;
}

body {
    background: #0a0a0a;
    color: #e0e0e0;
    font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
    display: flex;
    justify-content: center;
    align-items: center;
    min-height: 100vh;
    overflow: hidden;
}

.container {
    text-align: center;
    max-width: 800px;
    padding: 2rem;
}

.image-container {
    margin-bottom: 2rem;
    border-radius: 12px;
    overflow: hidden;
}

.image-container img {
    max-width: 100%;
    max-height: 50vh;
    object-fit: contain;
    border-radius: 12px;
}

.image-container.hidden {
    display: none;
}

.timer {
    font-size: 5rem;
    font-weight: 700;
    font-variant-numeric: tabular-nums;
    color: #ff6b35;
    margin-bottom: 1.5rem;
    letter-spacing: 0.05em;
}

.cta {
    font-size: 1.8rem;
    font-weight: 600;
    color: #4ecdc4;
    margin-bottom: 1rem;
    padding: 1rem 2rem;
    border: 2px solid #4ecdc4;
    border-radius: 8px;
    display: inline-block;
}

.message {
    font-size: 1.2rem;
    color: #666;
    margin-top: 1rem;
}

body.break-time .timer {
    color: #4ecdc4;
}

body.break-time .message {
    color: #4ecdc4;
    font-size: 1.5rem;
}

body.break-time .cta {
    display: none;
}
```

- [ ] **Step 3: Create script.js**

Create `home/.config/focus/block-page/script.js`:

```javascript
(function () {
    var countdownEl = document.getElementById("countdown");
    var ctaEl = document.getElementById("cta-text");
    var imageEl = document.getElementById("motivation-image");
    var imageContainer = document.getElementById("image-container");

    var fallbackCtas = [
        "Do 5 pushups",
        "Do 10 squats",
        "Stretch for 30 seconds",
        "Do 20 jumping jacks",
        "Hold a plank for 15 seconds",
    ];

    function pick(arr) {
        return arr[Math.floor(Math.random() * arr.length)];
    }

    // Load CTAs (from ctas.json if available, otherwise fallback)
    fetch("/ctas.json")
        .then(function (r) { return r.json(); })
        .then(function (ctas) {
            ctaEl.textContent = pick(ctas.length > 0 ? ctas : fallbackCtas);
        })
        .catch(function () {
            ctaEl.textContent = pick(fallbackCtas);
        });

    // Load random image
    fetch("/images.json")
        .then(function (r) { return r.json(); })
        .then(function (images) {
            if (images.length > 0) {
                imageEl.src = "/images/" + pick(images);
                imageEl.onerror = function () {
                    imageContainer.classList.add("hidden");
                };
            } else {
                imageContainer.classList.add("hidden");
            }
        })
        .catch(function () {
            imageContainer.classList.add("hidden");
        });

    // Load session end time and start countdown
    fetch("/session.json")
        .then(function (r) { return r.json(); })
        .then(function (data) {
            var endTime = data.end * 1000; // unix seconds to ms
            updateCountdown(endTime);
            setInterval(function () { updateCountdown(endTime); }, 1000);
        })
        .catch(function () {
            countdownEl.textContent = "BLOCKED";
        });

    function updateCountdown(endTime) {
        var remaining = Math.max(0, endTime - Date.now());

        if (remaining <= 0) {
            countdownEl.textContent = "BREAK TIME!";
            document.body.classList.add("break-time");
            document.querySelector(".message").textContent =
                "Go ahead, you earned it.";
            return;
        }

        var hours = Math.floor(remaining / 3600000);
        var mins = Math.floor((remaining % 3600000) / 60000);
        var secs = Math.floor((remaining % 60000) / 1000);

        if (hours > 0) {
            countdownEl.textContent =
                hours + ":" + pad(mins) + ":" + pad(secs);
        } else {
            countdownEl.textContent = mins + ":" + pad(secs);
        }
    }

    function pad(n) {
        return n < 10 ? "0" + n : "" + n;
    }
})();
```

- [ ] **Step 4: Test the block page locally**

Create temporary mock files and open in a browser:

```bash
cd ~/.config/focus/block-page
echo '{"end": 9999999999}' > session.json
echo '[]' > images.json
echo '["Do 5 pushups","Do 10 squats"]' > ctas.json
python3 -m http.server 8888 &
```

Open `http://localhost:8888` in a browser. Verify:
- Dark background with orange countdown timer
- A CTA in teal/green text
- "Stay focused. You got this." message

Then kill the server and clean up:
```bash
kill %1
rm -f session.json images.json ctas.json
```

- [ ] **Step 5: Stow and commit**

```bash
cd ~/work-flow-dotfiles
stow -v home
git add home/.config/focus/block-page/index.html \
        home/.config/focus/block-page/styles.css \
        home/.config/focus/block-page/script.js
git commit -m "feat(focus): add block page with countdown timer and CTA"
```

---

### Task 3: Focus CLI script

**Files:**
- Create: `home/.local/bin/focus`

This is the main CLI. It handles all commands: `on`, `off`, `status`, `list`, `add`, `remove`, `setup`. The background timer is a generated bash script that runs as root via `sudo nohup`.

- [ ] **Step 1: Create the focus script**

Create `home/.local/bin/focus`:

```bash
#!/usr/bin/env bash
set -euo pipefail

# ── Config ──────────────────────────────────────────────────────────
FOCUS_DIR="${HOME}/.config/focus"
SITES_FILE="${FOCUS_DIR}/sites.txt"
CTAS_FILE="${FOCUS_DIR}/ctas.txt"
IMAGES_DIR="${FOCUS_DIR}/images"
BLOCK_PAGE_DIR="${FOCUS_DIR}/block-page"
PID_FILE="${FOCUS_DIR}/focus.pid"
END_FILE="${FOCUS_DIR}/focus.end"
HOSTS_BAK="${FOCUS_DIR}/hosts.bak"
SESSION_JSON="${BLOCK_PAGE_DIR}/session.json"
IMAGES_JSON="${BLOCK_PAGE_DIR}/images.json"
CTAS_JSON="${BLOCK_PAGE_DIR}/ctas.json"
TIMER_SCRIPT="${FOCUS_DIR}/.timer.sh"
HOSTS_FILE="/etc/hosts"
MARKER_START="# FOCUS-MODE-START"
MARKER_END="# FOCUS-MODE-END"
DEFAULT_DURATION=90

# ── OS Detection ────────────────────────────────────────────────────
OS="linux"
case "$(uname -s)" in
    Darwin) OS="mac" ;;
esac

# ── Helpers ─────────────────────────────────────────────────────────

lock_hosts() {
    if [[ "$OS" == "linux" ]]; then
        sudo chattr +i "$HOSTS_FILE"
    else
        sudo chflags schg "$HOSTS_FILE"
    fi
}

unlock_hosts() {
    if [[ "$OS" == "linux" ]]; then
        sudo chattr -i "$HOSTS_FILE" 2>/dev/null || true
    else
        sudo chflags noschg "$HOSTS_FILE" 2>/dev/null || true
    fi
}

flush_dns() {
    if [[ "$OS" == "mac" ]]; then
        dscacheutil -flushcache 2>/dev/null || true
        killall -HUP mDNSResponder 2>/dev/null || true
    fi
}

is_active() {
    [[ -f "$END_FILE" ]]
}

time_remaining() {
    if ! is_active; then echo 0; return; fi
    local end now remaining
    end=$(cat "$END_FILE")
    now=$(date +%s)
    remaining=$((end - now))
    if (( remaining < 0 )); then echo 0; else echo "$remaining"; fi
}

format_time() {
    local total=$1
    local mins=$(( total / 60 ))
    local secs=$(( total % 60 ))
    if (( mins > 0 )); then
        printf "%dm %ds" "$mins" "$secs"
    else
        printf "%ds" "$secs"
    fi
}

random_cta() {
    if [[ -f "$CTAS_FILE" ]]; then
        shuf -n 1 "$CTAS_FILE"
    else
        echo "Do 5 pushups"
    fi
}

generate_manifests() {
    # Symlink images dir into block-page so Caddy can serve them
    ln -sfn "$IMAGES_DIR" "${BLOCK_PAGE_DIR}/images"

    # Images manifest
    if [[ -d "$IMAGES_DIR" ]] && compgen -G "${IMAGES_DIR}/*" > /dev/null 2>&1; then
        local first=true
        printf '[' > "$IMAGES_JSON"
        for f in "$IMAGES_DIR"/*; do
            [[ -f "$f" ]] || continue
            if $first; then first=false; else printf ',' >> "$IMAGES_JSON"; fi
            printf '"%s"' "$(basename "$f")" >> "$IMAGES_JSON"
        done
        printf ']' >> "$IMAGES_JSON"
    else
        echo '[]' > "$IMAGES_JSON"
    fi

    # CTAs manifest
    if [[ -f "$CTAS_FILE" ]]; then
        local first=true
        printf '[' > "$CTAS_JSON"
        while IFS= read -r line || [[ -n "$line" ]]; do
            [[ -z "$line" ]] && continue
            if $first; then first=false; else printf ',' >> "$CTAS_JSON"; fi
            printf '"%s"' "$line" >> "$CTAS_JSON"
        done < "$CTAS_FILE"
        printf ']' >> "$CTAS_JSON"
    else
        echo '[]' > "$CTAS_JSON"
    fi
}

cleanup_runtime() {
    rm -f "$PID_FILE" "$END_FILE" "$HOSTS_BAK"
    rm -f "$SESSION_JSON" "$IMAGES_JSON" "$CTAS_JSON"
    rm -f "${BLOCK_PAGE_DIR}/images"
    rm -f "$TIMER_SCRIPT"
}

cleanup_hosts() {
    unlock_hosts
    if [[ "$OS" == "mac" ]]; then
        sudo sed -i '' "/$MARKER_START/,/$MARKER_END/d" "$HOSTS_FILE"
    else
        sudo sed -i "/$MARKER_START/,/$MARKER_END/d" "$HOSTS_FILE"
    fi
    flush_dns
}

spawn_timer() {
    local seconds=$1

    # Build a self-contained cleanup script with all values baked in.
    # Runs as root (via sudo nohup) so it can modify /etc/hosts.
    {
        echo '#!/usr/bin/env bash'
        echo "sleep ${seconds}"
        echo ""
        # Remove immutability
        if [[ "$OS" == "linux" ]]; then
            echo "chattr -i '${HOSTS_FILE}' 2>/dev/null || true"
        else
            echo "chflags noschg '${HOSTS_FILE}' 2>/dev/null || true"
        fi
        # Remove focus entries from hosts
        if [[ "$OS" == "mac" ]]; then
            echo "sed -i '' '/${MARKER_START}/,/${MARKER_END}/d' '${HOSTS_FILE}'"
            echo "dscacheutil -flushcache 2>/dev/null || true"
            echo "killall -HUP mDNSResponder 2>/dev/null || true"
        else
            echo "sed -i '/${MARKER_START}/,/${MARKER_END}/d' '${HOSTS_FILE}'"
        fi
        # Remove runtime files
        echo "rm -f '${PID_FILE}' '${END_FILE}' '${HOSTS_BAK}'"
        echo "rm -f '${SESSION_JSON}' '${IMAGES_JSON}' '${CTAS_JSON}'"
        echo "rm -f '${BLOCK_PAGE_DIR}/images'"
        echo "rm -f '${TIMER_SCRIPT}'"
    } > "$TIMER_SCRIPT"
    chmod +x "$TIMER_SCRIPT"

    sudo nohup "$TIMER_SCRIPT" > /dev/null 2>&1 &
    echo $! > "$PID_FILE"
    disown $! 2>/dev/null || true
}

# ── Crash Recovery ──────────────────────────────────────────────────

check_recovery() {
    if ! is_active; then return 0; fi

    local remaining
    remaining=$(time_remaining)

    if (( remaining <= 0 )); then
        echo "Found expired focus session. Cleaning up..."
        cleanup_hosts
        cleanup_runtime
        echo "Done. Focus mode is off."
        return 0
    fi

    # Session active — check if timer process is still alive
    if [[ -f "$PID_FILE" ]]; then
        local pid
        pid=$(cat "$PID_FILE")
        if kill -0 "$pid" 2>/dev/null; then
            return 0  # Timer running, all good
        fi
    fi

    # Timer died (e.g., reboot) — re-spawn for remaining time
    echo "Focus session active ($(format_time "$remaining") left). Restarting timer..."
    spawn_timer "$remaining"
}

# ── Commands ────────────────────────────────────────────────────────

cmd_on() {
    local duration=${1:-$DEFAULT_DURATION}

    if is_active; then
        local remaining
        remaining=$(time_remaining)
        if (( remaining > 0 )); then
            echo "Focus mode already active. $(format_time "$remaining") remaining."
            return 1
        fi
        # Expired but not cleaned up
        cleanup_hosts
        cleanup_runtime
    fi

    if [[ ! -f "$SITES_FILE" ]]; then
        echo "Error: no sites.txt found at $SITES_FILE"
        echo "Run 'focus setup' or create it manually."
        return 1
    fi

    local seconds=$(( duration * 60 ))
    local end_time=$(( $(date +%s) + seconds ))

    # Backup hosts file
    sudo cp "$HOSTS_FILE" "$HOSTS_BAK"

    # Append blocked domains
    {
        echo "$MARKER_START"
        while IFS= read -r domain || [[ -n "$domain" ]]; do
            [[ -z "$domain" || "$domain" =~ ^# ]] && continue
            echo "127.0.0.1 $domain"
        done < "$SITES_FILE"
        echo "$MARKER_END"
    } | sudo tee -a "$HOSTS_FILE" > /dev/null

    # Write session files for the block page
    echo "$end_time" > "$END_FILE"
    echo "{\"end\": ${end_time}}" > "$SESSION_JSON"
    generate_manifests

    # Lock hosts + flush DNS
    lock_hosts
    flush_dns

    # Spawn background timer
    spawn_timer "$seconds"

    echo "Focus mode ON — ${duration} minutes. Go build something."
}

cmd_off() {
    if ! is_active; then
        echo "Focus mode is not active."
        return 0
    fi

    local remaining
    remaining=$(time_remaining)

    if (( remaining > 0 )); then
        echo "Nice try. $(format_time "$remaining") left. $(random_cta)."
        return 1
    fi

    # Timer expired — kill it if still running, then clean up
    if [[ -f "$PID_FILE" ]]; then
        local pid
        pid=$(cat "$PID_FILE")
        sudo kill "$pid" 2>/dev/null || true
    fi

    cleanup_hosts
    cleanup_runtime
    echo "Focus mode OFF. Take a break!"
}

cmd_status() {
    if ! is_active; then
        echo "Focus mode is not active."
        return 0
    fi

    local remaining
    remaining=$(time_remaining)

    if (( remaining <= 0 )); then
        echo "Focus session expired. Sites are unblocking (or run 'focus off')."
    else
        echo "Focus mode active. $(format_time "$remaining") remaining."
    fi
}

cmd_list() {
    if [[ ! -f "$SITES_FILE" ]]; then
        echo "No sites configured. Run: focus add <domain>"
        return 0
    fi
    echo "Blocked sites:"
    while IFS= read -r domain || [[ -n "$domain" ]]; do
        [[ -z "$domain" || "$domain" =~ ^# ]] && continue
        echo "  $domain"
    done < "$SITES_FILE"
}

cmd_add() {
    local domain=$1
    if grep -qx "$domain" "$SITES_FILE" 2>/dev/null; then
        echo "'$domain' is already in the block list."
        return 1
    fi
    echo "$domain" >> "$SITES_FILE"
    echo "Added '$domain'."
    regenerate_caddy
}

cmd_remove() {
    local domain=$1
    if ! grep -qx "$domain" "$SITES_FILE" 2>/dev/null; then
        echo "'$domain' is not in the block list."
        return 1
    fi
    if [[ "$OS" == "mac" ]]; then
        sed -i '' "\|^${domain}$|d" "$SITES_FILE"
    else
        sed -i "\|^${domain}$|d" "$SITES_FILE"
    fi
    echo "Removed '$domain'."
    regenerate_caddy
}

cmd_setup() {
    regenerate_caddy
}

# ── Caddy Integration ──────────────────────────────────────────────

regenerate_caddy() {
    local domains=()
    while IFS= read -r domain || [[ -n "$domain" ]]; do
        [[ -z "$domain" || "$domain" =~ ^# ]] && continue
        domains+=("$domain")
    done < "$SITES_FILE"

    if (( ${#domains[@]} == 0 )); then
        echo "No domains configured."
        return 0
    fi

    # Generate TLS certs via mkcert
    echo "Generating TLS certificates for ${#domains[@]} domains..."
    sudo mkcert \
        -cert-file /etc/caddy/certs/focus-cert.pem \
        -key-file /etc/caddy/certs/focus-cert-key.pem \
        "${domains[@]}"

    # Build Caddy focus block
    local domain_list
    domain_list=$(IFS=', '; echo "${domains[*]}")

    local focus_block
    focus_block="# FOCUS-BLOCK-START
${domain_list} {
    tls /etc/caddy/certs/focus-cert.pem /etc/caddy/certs/focus-cert-key.pem
    root * ${HOME}/.config/focus/block-page
    file_server
    try_files {path} /index.html
}
# FOCUS-BLOCK-END"

    # Update /etc/caddy/Caddyfile
    local caddyfile="/etc/caddy/Caddyfile"

    if grep -q '# FOCUS-BLOCK-START' "$caddyfile" 2>/dev/null; then
        # Remove old focus block
        if [[ "$OS" == "mac" ]]; then
            sudo sed -i '' '/# FOCUS-BLOCK-START/,/# FOCUS-BLOCK-END/d' "$caddyfile"
        else
            sudo sed -i '/# FOCUS-BLOCK-START/,/# FOCUS-BLOCK-END/d' "$caddyfile"
        fi
    fi

    # Append new focus block
    echo "" | sudo tee -a "$caddyfile" > /dev/null
    echo "$focus_block" | sudo tee -a "$caddyfile" > /dev/null

    # Reload Caddy
    echo "Reloading Caddy..."
    if sudo systemctl reload caddy 2>/dev/null; then
        echo "Caddy reloaded."
    else
        echo "Warning: could not reload Caddy. Run: sudo systemctl restart caddy"
    fi
}

# ── Usage ───────────────────────────────────────────────────────────

usage() {
    cat <<'USAGE'
Usage: focus <command> [args]

Commands:
  on [minutes]     Start focus session (default: 90 min)
  off              End session (only works after timer expires)
  status           Show if active and time remaining
  list             Show blocked sites
  add <domain>     Add domain to block list
  remove <domain>  Remove domain from block list
  setup            Generate certs and update Caddy config
USAGE
}

# ── Main ────────────────────────────────────────────────────────────

check_recovery

case "${1:-}" in
    on)      cmd_on "${2:-}" ;;
    off)     cmd_off ;;
    status)  cmd_status ;;
    list)    cmd_list ;;
    add)
        [[ -z "${2:-}" ]] && { echo "Usage: focus add <domain>"; exit 1; }
        cmd_add "$2"
        ;;
    remove)
        [[ -z "${2:-}" ]] && { echo "Usage: focus remove <domain>"; exit 1; }
        cmd_remove "$2"
        ;;
    setup)   cmd_setup ;;
    *)       usage ;;
esac
```

- [ ] **Step 2: Make executable and stow**

```bash
chmod +x ~/work-flow-dotfiles/home/.local/bin/focus
cd ~/work-flow-dotfiles && stow -v home
```

Verify: `which focus` should return `~/.local/bin/focus`.

- [ ] **Step 3: Test `focus` with no args**

```bash
focus
```

Expected output:
```
Usage: focus <command> [args]

Commands:
  on [minutes]     Start focus session (default: 90 min)
  ...
```

- [ ] **Step 4: Test `focus list`**

```bash
focus list
```

Expected output:
```
Blocked sites:
  instagram.com
  www.instagram.com
  ...
```

- [ ] **Step 5: Test `focus status` (no active session)**

```bash
focus status
```

Expected: `Focus mode is not active.`

- [ ] **Step 6: Commit**

```bash
cd ~/work-flow-dotfiles
git add home/.local/bin/focus
git commit -m "feat(focus): add focus CLI script with all commands"
```

---

### Task 4: Caddy integration (certs + Caddyfile)

**Files:**
- Modify: `/etc/caddy/Caddyfile` (live system config)
- Create: `/etc/caddy/certs/focus-cert.pem` (via mkcert)
- Create: `/etc/caddy/certs/focus-cert-key.pem` (via mkcert)

**Prereqs:** mkcert is already installed (`/usr/local/bin/mkcert`, v1.4.4). mkcert CA is already trusted (root at `~/.local/share/mkcert`).

- [ ] **Step 1: Verify mkcert CA is installed in system trust store**

```bash
mkcert -install
```

Expected: "The local CA is already installed in the system trust store" (or it installs it). This is idempotent.

- [ ] **Step 2: Run `focus setup` to generate certs and update Caddyfile**

```bash
focus setup
```

Expected output:
```
Generating TLS certificates for 10 domains...
Created a new certificate valid for 10 names [...]
Reloading Caddy...
Caddy reloaded.
```

- [ ] **Step 3: Verify certs exist**

```bash
ls -la /etc/caddy/certs/focus-cert.pem /etc/caddy/certs/focus-cert-key.pem
```

Expected: both files exist.

- [ ] **Step 4: Verify Caddyfile has focus block**

```bash
grep -A5 'FOCUS-BLOCK-START' /etc/caddy/Caddyfile
```

Expected: shows the focus block with all 10 blocked domains, tls directive, root, file_server, and try_files.

- [ ] **Step 5: Verify Caddy is running and serving the block page**

Temporarily add a hosts entry to test:

```bash
echo "127.0.0.1 testfocus.youtube.com" | sudo tee -a /etc/hosts > /dev/null
```

Wait — that won't work because `testfocus.youtube.com` isn't in Caddy's config. Instead, test by adding a real blocked domain temporarily:

```bash
# Add hosts entry for one blocked domain
echo "127.0.0.1 www.instagram.com" | sudo tee -a /etc/hosts > /dev/null

# Test with curl (expect HTML from our block page)
curl -sk https://www.instagram.com/ | head -5

# Clean up the test entry
sudo sed -i '/^127.0.0.1 www.instagram.com$/d' /etc/hosts
```

Expected: the curl output should contain `<title>Focus Mode</title>` (our block page HTML). The `-k` flag skips cert verification; if mkcert CA is trusted, you can omit it.

- [ ] **Step 6: Also update the dotfiles Caddyfile to stay in sync**

Read the current live Caddyfile and copy the focus block to the dotfiles version:

```bash
# Check if dotfiles Caddyfile already has focus block
grep -q 'FOCUS-BLOCK-START' ~/work-flow-dotfiles/system/caddy/Caddyfile && echo "already present" || echo "needs update"
```

If not present, append the focus block to the dotfiles Caddyfile to keep it in sync. The exact content will match what `focus setup` wrote to the live config.

- [ ] **Step 7: Commit**

```bash
cd ~/work-flow-dotfiles
git add system/caddy/Caddyfile
git commit -m "feat(focus): add Caddy route block for focus mode domains"
```

---

### Task 5: End-to-end test (1-minute session)

No files created. This task verifies the complete system works.

- [ ] **Step 1: Add a test image**

Download or copy any image into the images directory:

```bash
# Use a simple placeholder if no images available
convert -size 400x300 xc:'#1a1a2e' -fill '#e94560' -gravity center \
    -pointsize 40 -annotate 0 'STAY FOCUSED' ~/.config/focus/images/test.png 2>/dev/null \
    || echo "No ImageMagick — skip test image, block page will hide image container"
```

If `convert` is not available, just skip this — the block page gracefully hides the image container when no images exist.

- [ ] **Step 2: Start a 1-minute focus session**

```bash
focus on 1
```

Expected: `Focus mode ON — 1 minutes. Go build something.`

- [ ] **Step 3: Verify hosts file is modified and locked**

```bash
grep 'FOCUS-MODE-START' /etc/hosts
sudo lsattr /etc/hosts 2>/dev/null | grep -o 'i' || echo "not immutable"
```

Expected: the FOCUS-MODE-START marker is present. On Linux, the `i` (immutable) attribute is shown.

- [ ] **Step 4: Verify block page in browser**

Open `https://www.youtube.com` in Chrome. Expected:
- Dark page with orange countdown timer showing ~0:5X
- A teal exercise CTA (e.g., "Do 5 pushups")
- If test image exists, it's displayed
- "Stay focused. You got this." message
- No browser security warning (mkcert cert is trusted)

- [ ] **Step 5: Verify music.youtube.com still works**

Open `https://music.youtube.com` in Chrome. Expected: YouTube Music loads normally (not blocked).

- [ ] **Step 6: Try to cheat**

```bash
focus off
```

Expected: `Nice try. Xm Xs left. <random exercise CTA>.`

```bash
sudo vim /etc/hosts
```

Expected: error about immutable file.

- [ ] **Step 7: Verify focus status**

```bash
focus status
```

Expected: `Focus mode active. Xm Xs remaining.`

- [ ] **Step 8: Wait for session to expire**

Wait for the countdown to reach zero (~1 minute from start).

```bash
# Wait and then check
sleep 70
focus status
```

Expected: `Focus mode is not active.`

- [ ] **Step 9: Verify cleanup**

```bash
grep 'FOCUS-MODE-START' /etc/hosts && echo "FAIL: still blocked" || echo "OK: hosts cleaned"
sudo lsattr /etc/hosts 2>/dev/null | grep -o 'i' && echo "FAIL: still immutable" || echo "OK: not immutable"
ls ~/.config/focus/focus.pid 2>/dev/null && echo "FAIL: pid file exists" || echo "OK: cleaned up"
```

Expected: all checks pass (hosts cleaned, not immutable, runtime files removed).

- [ ] **Step 10: Verify sites are accessible again**

Open `https://www.youtube.com` in Chrome. Expected: YouTube loads normally.

- [ ] **Step 11: Test crash recovery**

```bash
# Start another 1-min session
focus on 1

# Find and kill the timer process
cat ~/.config/focus/focus.pid
sudo kill $(cat ~/.config/focus/focus.pid)

# Run any focus command — should detect dead timer and re-spawn
focus status
```

Expected: `Focus session active (Xs left). Restarting timer...` followed by the status.

Wait for session to expire, then verify cleanup as in Step 9.

- [ ] **Step 12: Change default duration back to 90 minutes**

Once all tests pass, the default duration is already 90 minutes in the script (`DEFAULT_DURATION=90`). No change needed — the 1-minute test used `focus on 1` which overrides the default.

If all tests pass, the focus mode tool is complete and ready for daily use.
