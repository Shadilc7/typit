# Typit ⚡

> **Multiplayer Coding Typing Race Platform** — Real-time typing speed races on real code snippets for programmers and competitive typists.

Typit is a full-stack, real-time typing speed and race platform inspired by TypeRacer and Speedcoder. Players can practice solo with pacing target bots across various programming languages, or host and join live multiplayer race rooms with synchronized countdowns, live progress broadcasts, and instant results.

---

## 📑 Table of Contents

- [Overview & Key Features](#-overview--key-features)
- [Architecture & System Flow](#-architecture--system-flow)
- [Tech Stack](#-tech-stack)
- [Repository Structure](#-repository-structure)
- [Getting Started](#-getting-started)
  - [Prerequisites](#prerequisites)
  - [Backend Setup (Rails 8 + PostgreSQL)](#backend-setup-rails-8--postgresql)
  - [Frontend Setup (React 19 + Vite)](#frontend-setup-react-19--vite)
- [Running the Application](#-running-the-application)
- [Testing & Quality Assurance](#-testing--quality-assurance)
- [Documentation Directory](#-documentation-directory)

---

## ⚡ Overview & Key Features

### 🎮 Gameplay Mechanics
- **Real-Time Strict-Mode Typing**: Character-by-character validation requiring players to backspace and correct typos before advancing, ensuring 100% text correctness at completion.
- **Accurate WPM & Accuracy Metrics**: Live calculation of Words Per Minute (`(correct_chars / 5) / elapsed_minutes`) and accuracy percentage.
- **Synthesized Web Audio SFX**: Realistic mechanical switch keypress sounds, error alerts, countdown beeps, and victory chimes powered by the Web Audio API with zero external audio assets.
- **Solo Practice with Target Pacing Bots**: Practice against configurable AI ghost racers (Beginner 30 WPM, Intermediate 50 WPM, Pro 70 WPM, Master 100 WPM).
- **Custom Snippet Mode**: Input your own text or code snippet to practice custom drills.

### 🏁 Real-Time Multiplayer Races
- **Instant Room Creation & Joining**: Create rooms with optional language and difficulty filters, and share 6-character room codes or direct join links (`?room=CODE`).
- **Synchronized Race Countdown**: Server-timestamped 5-second countdown ensuring fair starts across all network latencies.
- **Live 60 FPS Animated Race Track**: Hardware-accelerated CSS `translate3d` runners tracking each racer's real-time progress and live speed.
- **Dynamic Leaderboard & Rematch System**: Post-race podium scoreboards, instant rematch functionality preserving connected players, and seamless lobby navigation.

### 🛡️ Anti-Cheat & Security
- **Server-Side Verification**: Final WPM and accuracy metrics are recalculable on the backend from timestamps and character counts via `WpmValidationService`.
- **Zero-Friction Guest Auth**: Anonymous guest sessions backed by UUID tokens stored in `sessionStorage` allow instant multi-tab testing and seamless multiplayer without mandatory signups.

---

## 🏗 Architecture & System Flow

```mermaid
flowchart TD
    subgraph Frontend["Frontend (React 19 + TypeScript + Vite)"]
        UI[App UI / Views]
        TE[useTypingEngine Hook]
        CableClient[ActionCable Consumer]
        Audio[Sound Synthesizer]
        UI --> TE
        UI --> CableClient
        TE --> Audio
    end

    subgraph Backend["Backend (Ruby on Rails 8 API)"]
        REST[API Controllers /api/v1]
        CableServer[RaceChannel /cable]
        WpmValidator[WpmValidationService]
        REST --> WpmValidator
        CableServer --> WpmValidator
    end

    subgraph Database["PostgreSQL"]
        Users[(Users)]
        Snippets[(Snippets)]
        Races[(Races)]
        RaceParticipants[(Race Participants)]
        TypingResults[(Typing Results)]
    end

    CableClient <==>|WebSockets / ActionCable| CableServer
    UI <==>|HTTP REST / JSON| REST
    REST --> Database
    CableServer --> Database
```

---

## 🛠 Tech Stack

| Layer | Technology | Description |
| :--- | :--- | :--- |
| **Frontend Framework** | [React 19](https://react.dev/) | React core with hooks and modern state management |
| **Build Tooling** | [Vite 8](https://vitejs.dev/) & [TypeScript](https://www.typescriptlang.org/) | Fast ESM dev server and strict type checking |
| **Styling** | Vanilla CSS Modules | Modular CSS with theme variables and responsive layouts |
| **Frontend Real-time** | `@rails/actioncable` | Official ActionCable WebSocket client for React |
| **Frontend Testing** | [Vitest](https://vitest.dev/) + React Testing Library | Unit and component test runner |
| **Backend Framework** | [Ruby on Rails 8.0.1](https://rubyonrails.org/) | Rails API mode with ActionCable |
| **Ruby Version** | Ruby 3.3+ | Modern Ruby runtime |
| **Database** | [PostgreSQL](https://www.postgresql.org/) | Relational database with UUID (`pgcrypto`) support |
| **Real-time Backend** | ActionCable (`solid_cable` / Redis) | WebSocket channels for multiplayer race coordination |
| **Backend Testing** | RSpec Rails, FactoryBot, Faker | Behavioral and unit test suite |

---

## 📂 Repository Structure

```
typit/
├── AGENTS.md                   # AI pair programming guidelines & context
├── README.md                   # Project overview & documentation
├── Docs/                       # Detailed architecture and API documentation
│   ├── ARCHITECTURE.md         # Deep-dive architecture & protocol spec
│   ├── API_REFERENCE.md        # REST & ActionCable endpoints reference
│   └── typing-game-agent-prompt.md # Initial project specifications
├── backend/                    # Ruby on Rails 8 API backend
│   ├── app/
│   │   ├── channels/           # ActionCable WebSocket channels (RaceChannel)
│   │   ├── controllers/api/v1/ # REST API controllers (Guests, Races, Snippets, Leaderboards)
│   │   ├── models/             # ActiveRecord models (User, Snippet, Race, RaceParticipant, TypingResult)
│   │   └── services/           # Business logic & validators (WpmValidationService)
│   ├── config/                 # Routes, database, ActionCable, CORS configs
│   ├── db/                     # Migrations, schema, and seed data (20+ snippets)
│   └── spec/                   # RSpec test suite
└── frontend/                   # React 19 + TypeScript + Vite frontend
    ├── src/
    │   ├── components/         # Shared UI components (RaceTrack, RunnerSvg, CarSvg)
    │   ├── data/               # Static fallback snippets
    │   ├── features/
    │   │   ├── typing/         # Typing engine hook, TypingArea, CodeDisplay, StatsPanel, ResultsScreen
    │   │   └── multiplayer/    # MultiplayerArea lobby, room state, MultiplayerScoreboard
    │   ├── services/           # API client, ActionCable consumer, Web Audio synthesizer
    │   ├── utils/              # Ranking and score computation utilities
    │   └── test/               # Test configuration and setup
    ├── package.json
    └── vite.config.ts
```

---

## 🚀 Getting Started

### Prerequisites

Ensure you have the following installed on your machine:
- **Node.js**: `v20.x` or higher (`npm` `v10.x` or higher)
- **Ruby**: `v3.2` or `v3.3`
- **Bundler**: `gem install bundler`
- **PostgreSQL**: `v14` or higher (running and accessible)

---

### Backend Setup (Rails 8 + PostgreSQL)

1. Navigate to the backend directory:
   ```bash
   cd backend
   ```

2. Install Ruby dependencies:
   ```bash
   bundle install
   ```

3. Configure your database in `config/database.yml` if necessary, then create, migrate, and seed the database:
   ```bash
   bin/rails db:create
   bin/rails db:migrate
   bin/rails db:seed
   ```

4. Start the Rails API and ActionCable server:
   ```bash
   bin/rails server -p 3000
   ```
   *The backend API will be available at `http://localhost:3000` and WebSocket cable at `ws://localhost:3000/cable`.*

---

### Frontend Setup (React 19 + Vite)

1. Navigate to the frontend directory:
   ```bash
   cd frontend
   ```

2. Install Node dependencies:
   ```bash
   npm install
   ```

3. Start the Vite development server:
   ```bash
   npm run dev
   ```
   *The frontend will run at `http://localhost:5173` (or the next available port).*

---

## 🏃 Running the Application

1. **Solo Practice**:
   - Open `http://localhost:5173` in your browser.
   - Click **Solo Practice** to start typing snippets immediately.
   - Toggle language filters, select a target bot pace, or switch between dark/light themes and audio feedback.

2. **Multiplayer Race**:
   - Click **Multiplayer** from the navigation bar.
   - Click **Create Race Room** to host a new game.
   - Copy the shareable invite link or 6-character room code and open it in a second browser window / tab (or incognito).
   - Once all players join, the host clicks **Start Race**.
   - Watch the countdown and race live on the visual track!

---

## 🧪 Testing & Quality Assurance

### Running Frontend Tests
```bash
cd frontend
npm run test           # Run Vitest test suite once
npm run test:watch     # Run Vitest in interactive watch mode
npm run lint           # Run Oxlint fast linter
```

### Running Backend Tests
```bash
cd backend
bundle exec rspec      # Run RSpec test suite
```

---

## 📚 Documentation Directory

- [Architecture & Protocol Specification](file:///home/shadil/MyFiles/Projects/typit/Docs/ARCHITECTURE.md)
- [REST & WebSocket API Reference](file:///home/shadil/MyFiles/Projects/typit/Docs/API_REFERENCE.md)
- [AI Coding Agent Guidelines (AGENTS.md)](file:///home/shadil/MyFiles/Projects/typit/AGENTS.md)
