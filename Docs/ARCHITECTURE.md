# System Architecture & Technical Specifications

This document outlines the detailed architectural design, communication protocols, state machines, and mathematical models underpinning **Typit**.

---

## 1. High-Level Architecture Overview

Typit follows a decoupled client-server architecture with dual-transport communication (HTTP REST for transactional/static resources, WebSockets for bidirectional low-latency game coordination):

```
┌─────────────────────────────────────────────────────────────┐
│                    Browser Client (React 19)                │
│                                                             │
│  ┌───────────────────────┐       ┌────────────────────────┐ │
│  │   Typing Engine Hook  │       │  RaceTrack / Animation │ │
│  │  - Character status   │       │  - 60 FPS Translate3D  │ │
│  │  - Strict corrections │       │  - Dynamic Live Ranks  │ │
│  │  - Audio synthesizer  │       │  - Runner SVG avatars  │ │
│  └──────────┬────────────┘       └───────────▲────────────┘ │
│             │                                │              │
│             ▼                                │              │
│  ┌───────────────────────┐       ┌───────────┴────────────┐ │
│  │   REST Client (api)   │       │   ActionCable Client   │ │
│  │  - Token management   │       │  - Throttled Progress  │ │
│  │  - Snippets & scores  │       │  - Race Event Handlers │ │
│  └──────────┬────────────┘       └───────────▲────────────┘ │
└─────────────┼────────────────────────────────┼──────────────┘
              │ HTTP / JSON                    │ WebSocket (/cable)
              ▼                                ▼
┌─────────────────────────────────────────────────────────────┐
│                 Ruby on Rails 8 API Backend                 │
│                                                             │
│  ┌───────────────────────┐       ┌────────────────────────┐ │
│  │   REST Controllers    │       │     RaceChannel        │ │
│  │  - /api/v1/guests     │       │  - Connection token    │ │
│  │  - /api/v1/races      │       │  - Stream management   │ │
│  │  - /api/v1/snippets   │       │  - Event broadcasting  │ │
│  └──────────┬────────────┘       └───────────┬────────────┘ │
│             │                                │              │
│             ▼                                ▼              │
│  ┌────────────────────────────────────────────────────────┐ │
│  │               WpmValidationService                     │ │
│  │  - Server-side recalculation of WPM & Accuracy         │ │
│  └──────────────────────────┬─────────────────────────────┘ │
└─────────────────────────────┼───────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────┐
│                   PostgreSQL Database                       │
│    (Users, Snippets, Races, RaceParticipants, TypingResults)│
└─────────────────────────────────────────────────────────────┘
```

---

## 2. Race Lifecycle State Machine

A multiplayer race transitions through four distinct states managed cooperatively by the server and client:

```mermaid
stateDiagram-v2
    [*] --> waiting: Host creates race room
    waiting --> waiting: Players join / leave (via room code or URL)
    waiting --> countdown: Host triggers start_race
    countdown --> in_progress: 5-second countdown expires (server timestamp)
    in_progress --> in_progress: Players type & broadcast throttled progress
    in_progress --> finished: All players finish OR timeout reached
    finished --> countdown: Host triggers rematch
    finished --> [*]: Players exit to lobby
```

### State Definitions

1. **`waiting`**:
   - Room is open and accepting new connections.
   - Host has authority to select language/difficulty or trigger race start.
   - Disconnected players in this state are purged from `race_participants`.

2. **`countdown`**:
   - Room locked to new entries.
   - The server sets `started_at = Time.current + 5.seconds` and broadcasts `race_starting`.
   - All clients synchronize their 5-second countdown to the server timestamp, neutralizing local client clock drift.
   - A background thread schedules automatic status transition to `in_progress` after 5 seconds.

3. **`in_progress`**:
   - Typing input is enabled on client.
   - Clients send throttled `update_progress` payloads (current character position, live WPM).
   - Server broadcasts updates to all subscribers on `race_{room_code}`.

4. **`finished`**:
   - Triggered when all participants finish or the race reaches completion.
   - Final results and rankings are computed and locked.
   - Host can issue a `rematch` action to select a fresh snippet and restart countdown for all currently connected participants.

---

## 3. Real-Time ActionCable Protocol Specification

### Connection & Authentication
- **Endpoint**: `ws://HOST/cable?token={guest_token_or_user_id}`
- **Authentication**: Verified in `ApplicationCable::Connection` via query param `token`. Unauthorized connections are rejected immediately.

### Channel Subscription
- **Channel**: `RaceChannel`
- **Params**: `{ room_code: "ABCDEF" }`
- **Stream**: `race_{room_code}`

### Client Actions (`perform`)

| Action | Caller | Payload | Description |
| :--- | :--- | :--- | :--- |
| `start_race` | Host | `{}` | Transitions race from `waiting` to `countdown` |
| `update_progress` | Any participant | `{ current_position: number, wpm: number, accuracy: number }` | Updates live character progress |
| `finish_race` | Any participant | `{ total_keystrokes, correct_chars, error_count, time_taken_seconds }` | Submits run data for server validation and completion |
| `rematch` | Host | `{}` | Selects new snippet, resets player positions, restarts countdown |

### Server Broadcasts (`ActionCable.server.broadcast`)

| Broadcast Action | Payload Keys | Trigger Condition |
| :--- | :--- | :--- |
| `player_joined` | `participant: { id, user_id, username, is_host, current_position, wpm }` | A new player subscribes to the channel |
| `player_left` | `user_id, username` | A player disconnects or leaves the room |
| `race_starting` | `started_at` (ISO8601 string) | Host initiates start race |
| `progress_updated` | `user_id, current_position, wpm, accuracy` | A player types characters |
| `player_finished` | `user_id, current_position, wpm, accuracy, finished_at` | A player completes the full snippet |
| `race_restarted` | `started_at, snippet: { title, language, difficulty, char_count, body }` | Host initiates a rematch |

---

## 4. Strict-Mode Typing Engine Mechanics

Typit employs a strict character verification model:

1. **Zero Skipping on Typos**:
   - When an incorrect character is pressed at `currentIndex`, the position is marked as `incorrect`.
   - The engine locks advancement until the user presses `Backspace` and corrects the typo.
2. **Guaranteed 100% Correct Completion**:
   - Because errors must be corrected in place, the text at `currentIndex == snippet.length` is guaranteed to match the target snippet.
3. **Accurate Keystroke Accounting**:
   - `correctChars`: Incremented only on valid forward character matches; decremented if backspacing over a previously correct character.
   - `totalKeystrokes`: Incremented on every valid keypress (including typos and backspaces).
   - `errorIndices`: A `Set<number>` tracking unique character positions where at least one typo occurred.

---

## 5. Metrics & Calculation Formulas

### Words Per Minute (WPM)
Typing speed standard definition equates 1 word to 5 characters:
$$\text{Elapsed Minutes} = \frac{\text{Elapsed Milliseconds}}{60\,000}$$
$$\text{WPM} = \frac{\text{Correct Characters} / 5}{\text{Elapsed Minutes}}$$

### Accuracy Percentage
$$\text{Accuracy} = \left( \frac{\text{Correct Characters}}{\text{Total Keystrokes Attempted}} \right) \times 100$$

### Server-Side Recalculation (`WpmValidationService`)
To prevent client-side score falsification, the Rails backend recomputes WPM and Accuracy upon completion:
```ruby
elapsed_minutes = typing_result.time_taken_seconds / 60.0
expected_wpm = (typing_result.correct_chars / 5.0) / elapsed_minutes
expected_accuracy = (typing_result.correct_chars.to_f / typing_result.total_keystrokes) * 100
```

---

## 6. Live Ranking & Sorting Algorithm

Multiplayer standings are computed continuously using the following multi-tier precedence rule:

```
1. Active players precede disconnected players (`left == true`).
2. Finished players precede unfinished players:
   ↳ Ranked among themselves by earliest `finishedAt` timestamp ascending (First across the finish line wins).
3. Active unfinished players:
   ↳ Ranked by highest `currentPosition` descending (Furthest along the track).
4. Tie-breaker:
   ↳ Highest live `wpm` descending.
```
