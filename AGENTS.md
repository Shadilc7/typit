# AGENTS.md — Typit Repository Agent Guidelines

This document provides foundational context, architectural conventions, and engineering rules for AI coding assistants working in the **Typit** codebase.

---

## 1. Project Overview & Core Philosophy

**Typit** is a real-time multiplayer code typing race platform built for developers.
Key domain constraints:
1. **Strict Correction Mode**: Players cannot bypass typos. When a mistake is typed, the cursor halts and requires backspacing to correct the character before advancing.
2. **Server-Side Validation**: Never blindly trust client-reported typing stats. Recompute and validate WPM and accuracy using server-side timestamps and character counts via `WpmValidationService`.
3. **Throttled WebSocket Broadcasts**: Never broadcast WebSockets on every individual keystroke. Client progress updates are throttled (150–250ms) to ensure low ActionCable overhead.
4. **Synchronized Race Countdown**: All players in a multiplayer room start at a server-provided timestamp (`started_at = Time.current + 5.seconds`), eliminating local clock discrepancies.
5. **Frictionless Guest Play**: Guest sessions are identified by UUID `guest_token` persisted in client `sessionStorage`. Each browser tab acts as an isolated player.

---

## 2. Technology Stack & Directory Map

### Backend (`/backend`)
- **Runtime & Framework**: Ruby 3.2+ / Ruby on Rails 8.0.1 (API + ActionCable)
- **Database**: PostgreSQL with UUID primary keys (`pgcrypto`)
- **Real-Time**: ActionCable over WebSockets (`/cable`) with `solid_cable`
- **Auth**: Devise with custom guest session extensions
- **Testing**: RSpec Rails, FactoryBot, Faker

### Frontend (`/frontend`)
- **Runtime & Framework**: Node 20+, React 19, TypeScript 5.8+, Vite 8
- **Styling**: Vanilla CSS Modules with CSS variables (`index.css`)
- **Real-Time**: `@rails/actioncable`
- **Testing & Linting**: Vitest 4+, React Testing Library, Oxlint

### Directory Layout
```
typit/
├── AGENTS.md                   # Agent guidelines & repository handbook
├── README.md                   # General overview & setup instructions
├── Docs/                       # System architecture & API references
├── backend/                    # Rails 8 backend application
│   ├── app/
│   │   ├── channels/           # ActionCable channels (RaceChannel)
│   │   ├── controllers/api/v1/ # API v1 controllers (Guests, Races, Snippets, Leaderboards)
│   │   ├── models/             # ActiveRecord models (User, Snippet, Race, RaceParticipant, TypingResult)
│   │   └── services/           # Validation & business logic (WpmValidationService)
│   ├── config/                 # Routes, database, cable, and environment configs
│   ├── db/                     # Migrations, schema, and seed files
│   └── spec/                   # RSpec test specs
└── frontend/                   # React + TypeScript frontend
    ├── src/
    │   ├── components/         # Reusable UI widgets (RaceTrack, RunnerSvg)
    │   ├── features/
    │   │   ├── typing/         # Solo typing engine, stats, results, display
    │   │   └── multiplayer/    # Multiplayer room, lobby, scoreboard
    │   ├── services/           # API fetchers, cable consumer, Web Audio synthesizer
    │   ├── utils/              # Ranking algorithms & helpers
    │   └── test/               # Vitest test setup
    └── vite.config.ts
```

---

## 3. Key Development Commands

### Frontend Commands (`cd frontend`)
```bash
npm run dev            # Start Vite dev server on http://localhost:5173
npm run build          # Typecheck & build production bundle
npm run test           # Run Vitest test suite once
npm run test:watch     # Run Vitest in interactive watch mode
npm run lint           # Run Oxlint linter
```

### Backend Commands (`cd backend`)
```bash
bin/rails server -p 3000   # Start Rails server on http://localhost:3000
bin/rails db:migrate       # Apply pending database migrations
bin/rails db:seed          # Seed database with code snippets
bin/rails console          # Interactive Rails console
bundle exec rspec          # Run backend RSpec test suite
```

---

## 4. Coding Standards & Architectural Rules

### A. Frontend Guidelines (React & TypeScript)
1. **Component Architecture**: Keep components focused and modular under `src/features/<feature>/` or `src/components/`.
2. **CSS Modules**: Always use CSS Modules (`*.module.css`) for component styling. Leverage CSS variables defined in `src/index.css` (`--bg-primary`, `--accent-cyan`, `--accent-purple`, `--text-primary`, etc.) for theme consistency.
3. **State vs. Refs in Hot Paths**: For high-frequency keystroke handling, use `useRef` for raw counters (`totalKeystrokesRef`, `correctCharsRef`, `startTimeRef`) to avoid unnecessary re-renders, and update state (`stats`) in controlled batches.
4. **Web Audio Safety**: The Web Audio synthesizer (`sound.ts`) must lazily initialize the `AudioContext` only on user interaction to comply with browser autoplay policies.

### B. Backend Guidelines (Rails & ActionCable)
1. **UUID Primary Keys**: All database tables use `id: :uuid, default: -> { "gen_random_uuid()" }`. Foreign keys must also be defined as `:uuid`.
2. **Controller Responses**: Controllers under `Api::V1` should return consistent JSON payloads and appropriate HTTP status codes (`:created`, `:unprocessable_entity`, `:not_found`, `:unauthorized`).
3. **WebSocket Threading**: When delaying race status transitions (such as 5-second countdowns), wrap background execution in `Rails.application.executor.wrap` to safely maintain database connection pools.
4. **Channel Unsubscription**: When players disconnect, cleanly broadcast `player_left` to all remaining peers and remove the participant from the database if the race is still in `waiting` status.

---

## 5. Anti-Cheat & Mathematical Formulas

- **WPM Formula**:
  $$\text{WPM} = \frac{\text{correct\_chars} / 5}{\text{elapsed\_seconds} / 60}$$
- **Accuracy Formula**:
  $$\text{Accuracy} = \left( \frac{\text{correct\_chars}}{\text{total\_keystrokes}} \right) \times 100$$
- **Sanity Threshold**: Recomputed speeds exceeding 250 WPM should be flagged during result verification.

---

## 6. Pre-Commit / Verification Checklist

Before completing tasks in this repository, always run:
1. **Frontend Tests**: `cd frontend && npm run test`
2. **Frontend Typecheck**: `cd frontend && npm run build`
3. **Backend Specs**: `cd backend && bundle exec rspec`
4. **Git Status**: Ensure no stray files or unwanted modifications exist.
