# Port Allocation Map

Source of truth: `ports.json` (machine-readable, projects should read from this)

This file is the human-readable reference. Keep it in sync with `ports.json`.

## Convention

Each project gets a **block of 100 ports** starting at `3x00`:
- `3x00` -- Frontend
- `3x10` -- Primary backend / API
- `3x11-3x19` -- Backend-related services (site origin, dashboard, etc.)
- `3x20` -- Secondary frontend (admin panel, etc.)
- `3x30` -- Database (Postgres, etc.)
- `3x40` -- Cache (Redis, etc.)

This leaves room for growth without collisions.

## Current Allocations

### coffee (3100-3199, except Convex)

| Service           | Port | Notes                                    |
|-------------------|------|------------------------------------------|
| Frontend (Vite)   | 3100 | TanStack Start                           |
| Convex Backend    | 3210 | Self-hosted Docker, Convex default       |
| Convex Site       | 3211 | Site origin, Convex default              |
| Convex Dashboard  | 6791 | Admin UI, Convex dashboard default       |

**Note:** Convex uses its hardcoded default ports (3210, 3211, 6791). When allocating new projects, skip 3210/3211 to avoid collision with coffee.

### doctana (3200-3299)

| Service           | Port | Notes                    |
|-------------------|------|--------------------------|
| Frontend (Web)    | 3200 | TanStack Start           |
| API (NestJS)      | 3210 | Backend                  |
| Admin App         | 3220 | TanStack Start           |
| PostgreSQL        | 3230 | Docker, maps to 5432     |
| Redis             | 3240 | Docker, maps to 6379     |

### artfulfam (3300-3399)

| Service           | Port | Notes                    |
|-------------------|------|--------------------------|
| Frontend (Next.js)| 3300 | Next.js 16               |
| Meilisearch       | 7700 | Docker, kept at default (hardcoded in shared script) |

## Adding a New Project

1. Pick the next available `3x00` block (next free: `3400`)
2. Add entries to `ports.json` and this file
3. Create a tmuxinator template in `~/.config/tmuxinator/<project>.yml`
4. Add domain to `/etc/hosts` and Caddy config
5. Update the project's `.env` / `package.json` to read from `ports.json` or use the assigned ports
