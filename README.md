# work-flow-dotfiles

Personal dev workstation setup: tmux-based workflow with session persistence, Tailscale remote access, and Caddy HTTPS reverse proxy for local development with cookie isolation across `.test` domains.

## What it sets up

- **tmux** with session persistence (resurrect/continuum), sessionx fuzzy session switching, and OSC 52 clipboard support (works over SSH)
- **tmuxinator** templates for each project (coffee, doctana, artfulfam) with pre-configured window layouts
- **Port allocation system** (`ports.json`) giving each project a dedicated block of 100 ports to avoid collisions
- **Caddy** reverse proxy with mkcert-generated HTTPS certificates for `.test` domains -- each project gets its own domain for cookie isolation
- **Tailscale** for secure remote access to the workstation from any device
- **Hardened SSH** locked to Tailscale interface only, key-based authentication, no root login
- **zsh** with oh-my-zsh, autosuggestions, syntax highlighting, and oh-my-posh prompt
- **GNU Stow** for symlink-based dotfile management
- **Focus mode** — CLI tool that hard-blocks distracting sites (IG, FB, YouTube, Twitch) during work sessions, replaces them with a motivational block page served by Caddy. See [Focus mode](#focus-mode-standalone).

## Workstation setup (Linux)

Clean install on a fresh Linux machine:

```bash
git clone <repo-url> ~/work-flow-dotfiles
cd ~/work-flow-dotfiles
./install.sh
sudo tailscale up       # authenticate with your tailnet
sudo scripts/setup-system.sh
```

After setup:

1. Open tmux and press `prefix + I` (Ctrl-d then Shift-i) to install tmux plugins
2. Add `/etc/hosts` entries printed by the setup script
3. Push your SSH public key from your client machine

## Adding a new project

1. **Update `home/work/ports.json`** with the new project, domain, and port assignments
2. **Update `home/work/ports.md`** with the human-readable entry
3. **Create a tmuxinator template** at `home/.config/tmuxinator/PROJECT.yml`
4. **Add a Caddy block** in `system/caddy/Caddyfile` with the new domain(s)
5. **Regenerate certificates** to include the new domain:
   ```bash
   sudo scripts/regenerate-certs.sh
   ```
6. **Reload Caddy:**
   ```bash
   sudo systemctl reload caddy
   ```
7. **Add the domain to `/etc/hosts`** on the workstation and any client machines:
   ```
   127.0.0.1  newproject.test
   ```

## Focus mode (standalone)

CLI tool that hard-blocks distracting sites during work sessions. Visiting a blocked site shows a motivational block page (via Caddy) with a countdown timer, a random image from your collection, and a physical exercise prompt ("Do 5 pushups", etc). `/etc/hosts` is made immutable (`chattr +i`) so even `sudo` can't undo the block until the timer expires.

**Commands:**

| Command | What it does |
|---------|--------------|
| `focus on [minutes]` | Start a session (default: 90 min) |
| `focus off` | End session (only works after timer expires) |
| `focus status` | Show time remaining |
| `focus list` | Show blocked sites |
| `focus add <domain>` | Add domain + regenerate Caddy certs/config |
| `focus remove <domain>` | Remove domain + regenerate Caddy certs/config |
| `focus setup` | Generate certs and update Caddyfile |

Default blocked sites: Instagram, Facebook, YouTube (but not `music.youtube.com`), Twitch.

### Prerequisites

- Linux (Ubuntu/Debian tested) or macOS
- `bash`, `sudo`
- [Caddy](https://caddyserver.com/) v2.x running as a systemd service (`/etc/caddy/Caddyfile`)
- [mkcert](https://github.com/FiloSottile/mkcert) installed and CA trusted (`mkcert -install`)

### Standalone install

```bash
git clone https://github.com/Ghost-hk/work-flow-dotfiles.git /tmp/dotfiles

# Install the CLI + config
mkdir -p ~/.local/bin ~/.config/focus/images
cp /tmp/dotfiles/home/.local/bin/focus ~/.local/bin/focus
chmod +x ~/.local/bin/focus
cp /tmp/dotfiles/home/.config/focus/sites.txt ~/.config/focus/
cp /tmp/dotfiles/home/.config/focus/ctas.txt ~/.config/focus/
cp -r /tmp/dotfiles/home/.config/focus/block-page ~/.config/focus/

# Let Caddy (running as the 'caddy' user) traverse your home to reach the block page
chmod 711 ~ ~/.config

# Generate Caddy TLS certs + add the focus route block to /etc/caddy/Caddyfile
focus setup

# Ensure ~/.local/bin is in your PATH (if not already)
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc  # or ~/.bashrc
```

### Add motivational images

Drop any image files (png/jpg/webp) into `~/.config/focus/images/`. They're picked at random when a blocked site loads. If the directory is empty, the block page hides the image section.

### Customize exercise prompts

Edit `~/.config/focus/ctas.txt` — one prompt per line. Used both on the block page and when you try `focus off` before the timer expires.

### Chrome tip

Chrome caches DNS internally. After `focus on`, close any open tabs for the blocked sites so Chrome does a fresh DNS lookup. If you want faster DNS propagation generally, turn off `chrome://settings/security` → "Use secure DNS".

## Client setup (connecting from Mac / Linux / Windows WSL)

### 1. Install Tailscale

Install Tailscale on your client and log into the same tailnet as the workstation.

### 2. Get the workstation's Tailscale hostname

On the workstation:

```bash
tailscale status
```

Note the hostname (e.g., `workstation`) or the Tailscale IP.

### 3. Set up SSH

Generate a key if you don't have one:

```bash
ssh-keygen -t ed25519
```

Copy your public key to the workstation's `~/.ssh/authorized_keys`. Since password auth is disabled, you'll need another way to get the key there (e.g., paste it manually via a console session, or temporarily enable password auth):

```bash
# On the workstation, add the client's pubkey:
echo "ssh-ed25519 AAAA... you@client" >> ~/.ssh/authorized_keys
```

Add an SSH config entry on your client (`~/.ssh/config`):

```
Host workstation
    HostName <tailscale-hostname-or-ip>
    User dawdi
    IdentityFile ~/.ssh/id_ed25519
```

Then connect:

```bash
ssh workstation
```

### 4. (Optional) Install mosh

For resilient connections that survive network changes and sleep:

```bash
# Client (Mac)
brew install mosh

# Client (Linux)
sudo apt install mosh

# Connect
mosh workstation
```

### 5. (Optional) Add .test domains to client /etc/hosts

Point `.test` domains to the workstation's Tailscale IP so you can access dev sites from your client browser.

**Linux** -- edit `/etc/hosts`:

```
100.x.y.z  coffee.test doctana.test artfulfam.test convex.coffee.test convex-site.coffee.test
```

**Mac** -- edit `/etc/hosts`, then flush DNS:

```bash
sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder
```

**Windows** -- edit `C:\Windows\System32\drivers\etc\hosts` as Administrator.

### 6. (Optional) Trust the workstation's mkcert CA

This eliminates HTTPS certificate warnings when accessing `.test` sites from the client browser.

Copy the root CA from the workstation:

```bash
scp workstation:~/.local/share/mkcert/rootCA.pem /tmp/linux-rootCA.pem
```

**Mac:**

```bash
sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain /tmp/linux-rootCA.pem
```

**Linux:**

```bash
sudo cp /tmp/linux-rootCA.pem /usr/local/share/ca-certificates/linux-rootCA.crt
sudo update-ca-certificates
```

**Windows (WSL):** Follow [Microsoft's documentation](https://learn.microsoft.com/en-us/skype-sdk/sdn/articles/installing-the-trusted-root-certificate) for adding trusted root certificates.

## Files overview

```
work-flow-dotfiles/
├── home/                          # Stow package (symlinked to ~/)
│   ├── .config/
│   │   ├── tmux/tmux.conf         # tmux configuration
│   │   ├── tmuxinator/            # Per-project session templates
│   │   │   ├── coffee.yml
│   │   │   ├── doctana.yml
│   │   │   └── artfulfam.yml
│   │   └── ghostty/config         # Ghostty terminal theme
│   ├── .local/bin/
│   │   ├── tmux-sessionizer       # Fuzzy session switcher (fzf)
│   │   └── focus                  # Focus mode CLI (site blocker)
│   ├── .config/focus/             # Focus mode config + block page
│   │   ├── sites.txt              # Blocked domains
│   │   ├── ctas.txt               # Exercise prompts
│   │   └── block-page/            # Static HTML block page
│   ├── .zshrc                     # Shell configuration
│   └── work/
│       ├── ports.json             # Machine-readable port allocations
│       └── ports.md               # Human-readable port reference
├── system/                        # System configs (copied by setup-system.sh)
│   ├── caddy/Caddyfile            # Reverse proxy config
│   └── ssh/hardened.conf          # SSH hardening (Tailscale-only)
├── scripts/
│   ├── setup-system.sh            # System config installer (run as root)
│   └── regenerate-certs.sh        # mkcert certificate regeneration
├── install.sh                     # Main install script (run as user)
└── README.md
```

## Troubleshooting

### mkcert CA trust / browser certificate warnings

If your client browser shows certificate warnings for `.test` domains, the root CA may need to be re-copied and re-trusted. Re-run the copy/trust steps in the client setup section above.

### tmux plugins not installed

If tmux shows errors about missing plugins, open tmux and press `prefix + I` (Ctrl-d then Shift-i). TPM will download and install all plugins defined in `tmux.conf`.

### SSH connection refused

- Verify Tailscale is authenticated on both machines: `tailscale status`
- Verify the `ListenAddress` in `/etc/ssh/sshd_config.d/hardened.conf` matches the workstation's current Tailscale IP (`tailscale ip -4`)
- If the Tailscale IP changed, re-run `sudo scripts/setup-system.sh` to update the SSH config

### Caddy won't start

- Validate the config: `sudo caddy validate --config /etc/caddy/Caddyfile`
- Check certificate file permissions (should be 644): `ls -la /etc/caddy/certs/`
- Check Caddy logs: `journalctl -u caddy --no-pager -n 50`

### Stow conflicts

If `stow` reports conflicts, it means an existing file (not a symlink) is in the way. The install script backs these up automatically, but if you run stow manually:

```bash
mv ~/.zshrc ~/.zshrc.bak
cd ~/work-flow-dotfiles && stow -t $HOME home
```

## License

MIT
