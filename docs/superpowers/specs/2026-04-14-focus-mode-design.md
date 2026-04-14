# Focus Mode — Design Spec

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task.

**Goal:** A CLI tool that hard-blocks distracting websites for a fixed duration, replacing them with a motivational block page showing user-provided images, physical exercise CTAs, and a countdown timer.

**Problem:** During agent wait time (~20 min implementation tasks), the user opens social media on autopilot and gets stuck doom scrolling. The tool must make this physically impossible for the session duration — not a suggestion, a hard block with no easy override.

---

## Blocked Sites (v1)

| Site | Domains | Notes |
|------|---------|-------|
| Instagram | `instagram.com`, `www.instagram.com` | |
| Facebook | `facebook.com`, `www.facebook.com`, `m.facebook.com` | |
| YouTube | `youtube.com`, `www.youtube.com`, `m.youtube.com` | `music.youtube.com` is NOT blocked |
| Twitch | `twitch.tv`, `www.twitch.tv` | |

The site list is configurable via `~/.config/focus/sites.txt` (one domain per line). The `focus add/remove` commands manage this file.

**YouTube Music caveat:** `music.youtube.com` is excluded from the block list so it resolves via normal DNS. Some UI features may degrade since API calls may route through `youtube.com`. Audio playback should still work since streams come from `googlevideo.com` (not blocked).

---

## Architecture

### Components

1. **`focus` CLI script** (`~/.local/bin/focus`) — single bash script, the only user interface.

2. **Block mechanism** — `/etc/hosts` entries pointing blocked domains to `127.0.0.1`, locked with filesystem immutability flag (`chattr +i` on Linux, `chflags schg` on Mac) so even root cannot edit until the timer expires.

3. **Background timer** — a background process (`sleep` + cleanup) that waits for the session to expire, then removes the immutability flag and restores the original `/etc/hosts`.

4. **Block page** — static HTML file served by Caddy. Displays a random motivational image, a random physical exercise CTA, and a live countdown timer.

5. **Caddy integration** — route blocks added to the existing Caddyfile for all blocked domains, using `mkcert`-generated TLS certs. Routes are always present in the config but only receive traffic when `/etc/hosts` redirects domains to `127.0.0.1`.

### File Layout

```
Stowed via work-flow-dotfiles (persistent config):
  home/.local/bin/focus                     → CLI script
  home/.config/focus/sites.txt              → blocked domains, one per line
  home/.config/focus/ctas.txt               → exercise prompts, one per line
  home/.config/focus/block-page/index.html  → block page
  home/.config/focus/block-page/styles.css  → block page styles
  home/.config/focus/block-page/script.js   → countdown + random image/CTA logic
  system/caddy/Caddyfile                    → updated with focus route blocks

Not stowed (user-provided / runtime):
  ~/.config/focus/images/                   → user's motivational images
  ~/.config/focus/focus.pid                 → background timer PID (runtime only)
  ~/.config/focus/focus.end                 → session end unix timestamp (runtime only)
  ~/.config/focus/block-page/session.json   → end timestamp for block page JS (runtime only)
  ~/.config/focus/block-page/images.json    → image manifest for block page JS (runtime only)
```

---

## CLI Interface

```
focus on [minutes]    Start a focus session (default: 90 min)
focus off             End session (only works after timer expires)
focus status          Show if active, time remaining
focus list            Show blocked sites
focus add <domain>    Add domain to block list
focus remove <domain> Remove domain from block list
```

All commands that modify `/etc/hosts` require `sudo`. The script prompts for it internally.

---

## Session Lifecycle

### Starting a Session (`focus on`)

1. Check no session is already active (exit with message if so).
2. Copy current `/etc/hosts` to `~/.config/focus/hosts.bak`.
3. Append blocked domains from `sites.txt` as `127.0.0.1 <domain>` entries, wrapped in marker comments (`# FOCUS-MODE-START` / `# FOCUS-MODE-END`).
4. Write session end unix timestamp to `~/.config/focus/focus.end`.
5. Write `block-page/session.json` with `{ "end": <unix_timestamp> }` for the block page JS.
6. Set immutability flag on `/etc/hosts` (`chattr +i` Linux / `chflags schg` Mac).
7. Spawn background timer: `sleep <seconds> && cleanup` — saves PID to `focus.pid`.
8. Print: `"Focus mode ON — <N> minutes. Go build something."`

### During a Session

- `focus off` → checks `focus.end`, if time remaining: print `"Nice try. <N> minutes left. Do 5 pushups."` and exit.
- `focus status` → print time remaining or "Focus mode is not active."
- Visiting a blocked site → `/etc/hosts` redirects to `127.0.0.1` → Caddy serves block page → user sees random image + CTA + countdown.

### Session Expires

The background timer process wakes and runs cleanup:

1. Remove immutability flag (`chattr -i` Linux / `chflags noschg` Mac).
2. Remove the focus-mode block between marker comments from `/etc/hosts`.
3. Delete `hosts.bak`, `focus.pid`, `focus.end`, `block-page/session.json`, `block-page/images.json`.
4. Sites are now accessible. User discovers this naturally next time they try to procrastinate.

### Crash Recovery (Reboot Mid-Session)

On any `focus` command, the script first checks for orphaned state:

- If `focus.end` exists and timestamp is in the future → session still active. Re-spawn background timer for remaining duration. Inform user.
- If `focus.end` exists and timestamp is in the past → session expired during downtime. Run cleanup. Inform user.
- If `focus.end` does not exist → no active session.

This means a reboot does not let you cheat — the session persists across restarts.

### Anti-Cheat

| Attempt | Result |
|---------|--------|
| `focus off` before timer | Rejected with time remaining + exercise CTA |
| `sudo vim /etc/hosts` | Fails — file is immutable |
| `sudo chattr -i /etc/hosts` | Possible but requires conscious effort + knowledge. Sufficient friction. |
| Kill background timer PID | `/etc/hosts` stays locked. Next `focus` command detects orphan and re-spawns timer. |
| Reboot machine | Session persists (crash recovery). |

---

## Block Page

A single static HTML page served by Caddy when visiting any blocked domain.

**Content:**
- A random image from `~/.config/focus/images/` (JS reads a manifest of filenames)
- A random physical exercise CTA from a built-in list (e.g., "Do 5 pushups", "10 squats", "Stretch for 30 seconds", "20 jumping jacks", "Hold a plank for 15 seconds")
- A live countdown timer showing time until the session ends (reads `session.json`, updates every second via `setInterval`)
- When the countdown reaches zero, the page displays "Break time!" — sites unblock naturally on next visit.

**Image manifest:** The `focus` script generates `block-page/images.json` listing all filenames in `~/.config/focus/images/` whenever `focus on` is called. The block page JS reads this manifest to pick a random image. Images are symlinked or copied into `block-page/images/` so Caddy can serve them. This avoids directory listing issues.

**Styling:** Dark theme, centered layout, large countdown, large image. Keep it simple and striking.

---

## Caddy Integration

### TLS Certificates

Generate local trusted certificates for all blocked domains using `mkcert`:

```bash
mkcert -cert-file /etc/caddy/certs/focus-cert.pem \
       -key-file /etc/caddy/certs/focus-cert-key.pem \
       instagram.com www.instagram.com \
       facebook.com www.facebook.com m.facebook.com \
       youtube.com www.youtube.com m.youtube.com \
       twitch.tv www.twitch.tv
```

This must be re-run when domains are added/removed from `sites.txt`. The `focus add/remove` commands handle this.

### Caddyfile Routes

Added to the existing Caddyfile alongside dev proxy routes:

```
# Focus mode block page
instagram.com, www.instagram.com,
facebook.com, www.facebook.com, m.facebook.com,
youtube.com, www.youtube.com, m.youtube.com,
twitch.tv, www.twitch.tv {
    tls /etc/caddy/certs/focus-cert.pem /etc/caddy/certs/focus-cert-key.pem
    root * {$HOME}/.config/focus/block-page
    file_server
    try_files {path} /index.html
}
```

These routes are always present. They only receive traffic when `/etc/hosts` redirects the domains to `127.0.0.1`. When focus mode is off, the domains resolve to their real IPs and Caddy never sees the requests.

After modifying the Caddyfile, run `caddy reload` to apply.

---

## Platform Support

| Feature | Linux | Mac |
|---------|-------|-----|
| Immutability set | `chattr +i /etc/hosts` | `chflags schg /etc/hosts` |
| Immutability remove | `chattr -i /etc/hosts` | `chflags noschg /etc/hosts` |
| Hosts file path | `/etc/hosts` | `/etc/hosts` |
| DNS cache flush | Not needed (most distros) | `dscacheutil -flushcache; sudo killall -HUP mDNSResponder` |

The script detects the OS via `uname -s` and uses the appropriate commands. All other logic (Caddy, block page, file layout) is identical.

---

## Defaults

- **Session duration:** 90 minutes (1 minute for initial testing, changed back after verification)
- **No automatic break timer** — user manually starts the next session with `focus on`
- **No desktop notifications** — user discovers break naturally when sites load
