# Beatlix

A shared space for group activities - chat, screen share, listen to music, or just hang out together. Audio, video, and screen sharing are peer-to-peer via WebRTC. The server only stores the minimum needed for identity: user accounts and group IDs.

## Project Structure

```
beatlix/
├── app/
│   ├── beatlix-fe/          # Frontend (Vue 3 + Tailwind v4 + Vite)
│   └── beatlix-be/          # Backend (Rust, ntex HTTP server)
├── lib/
│   ├── crates/
│   │   └── beatlix-lighting/ # Lighting engine (Rust, wasm-pack target)
│   │       └── crates/       # Sub-crates (ecs, ecs-macros)
│   └── packages/
│       └── beatlix-lighting/ # npm wasm bindings for the lighting crate
├── homepage/                 # Static documentation site
└── plans/                    # Research and planning docs
```

## Development

Requires [Nix](https://nixos.org/) for the development shell (Rust toolchain, wasm-pack, Node, pnpm).

```bash
nix develop

pnpm install

# Build everything (Rust backend + wasm + frontend + homepage)
pnpm build

# Run all packages in dev mode
pnpm dev

# Lint all packages
pnpm lint
```

## Homepage only

```bash
pnpm docs:dev
pnpm docs:build
```

## Backend only

```bash
cargo build -p beatlix-be
cargo run -p beatlix-be
```

## Workspaces

**pnpm** workspace packages: `app/*`, `lib/packages/*`, `homepage`

**Cargo** workspace members: `lib/crates/beatlix-lighting`, `lib/crates/beatlix-lighting/crates/*`, `app/beatlix-be`
