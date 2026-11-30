# Typit API Reference

This document provides complete documentation for the REST API and ActionCable WebSocket interface.

- **Base REST URL**: `http://localhost:3000/api/v1`
- **WebSocket URL**: `ws://localhost:3000/cable`
- **Default Content Type**: `application/json`

---

## 🔐 Authentication & Session Headers

Typit supports anonymous guest sessions as well as authenticated users.

All requests requiring authentication expect the token in the `Authorization` HTTP header:

```http
Authorization: Bearer <guest_token_or_user_id>
```

---

## 📡 REST Endpoints

### 1. Guest Sessions

#### Create Guest User
Creates a new anonymous guest user session with an auto-generated username.

- **Endpoint**: `POST /api/v1/guests`
- **Auth Required**: No
- **Request Body**: None

**Response `201 Created`**:
```json
{
  "guest_token": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
  "username": "Guest_3a9f",
  "id": "f47ac10b-58cc-4372-a567-0e02b2c3d479"
}
```

---

### 2. User Profile

#### Get Current User Profile
Retrieves the profile of the currently authenticated user or guest.

- **Endpoint**: `GET /api/v1/me`
- **Auth Required**: Yes (`Bearer <token>`)

**Response `200 OK`**:
```json
{
  "id": "f47ac10b-58cc-4372-a567-0e02b2c3d479",
  "username": "SpeedyDev",
  "is_guest": true
}
```

#### Update User Profile / Username
Updates the current user's display name.

- **Endpoint**: `PATCH /api/v1/me`
- **Auth Required**: Yes (`Bearer <token>`)
- **Request Body**:
```json
{
  "user": {
    "username": "CodeNinja"
  }
}
```

**Response `200 OK`**:
```json
{
  "id": "f47ac10b-58cc-4372-a567-0e02b2c3d479",
  "username": "CodeNinja",
  "is_guest": true
}
```

---

### 3. Snippets

#### Get Random Snippet
Fetches a random code snippet, optionally filtered by language.

- **Endpoint**: `GET /api/v1/snippets`
- **Auth Required**: No
- **Query Parameters**:
  - `language` *(optional, string)*: Filter snippets by language (e.g. `javascript`, `ruby`, `python`, `typescript`, `text`).

**Response `200 OK`**:
```json
{
  "id": "3fa85f64-5717-4562-b3fc-2c963f66afa6",
  "title": "Binary Search",
  "language": "python",
  "difficulty": 3,
  "char_count": 258,
  "body": "def binary_search(arr, target):\n    low, high = 0, len(arr) - 1\n    ...",
  "created_at": "2026-07-11T12:00:00.000Z",
  "updated_at": "2026-07-11T12:00:00.000Z"
}
```

#### Get Snippet by ID
Fetches a specific snippet by UUID.

- **Endpoint**: `GET /api/v1/snippets/:id`
- **Auth Required**: No

**Response `200 OK`**:
```json
{
  "id": "3fa85f64-5717-4562-b3fc-2c963f66afa6",
  "title": "Fibonacci Generator",
  "language": "javascript",
  "difficulty": 2,
  "char_count": 164,
  "body": "function fibonacci(n) {\n  ...",
  "created_at": "2026-07-11T12:00:00.000Z",
  "updated_at": "2026-07-11T12:00:00.000Z"
}
```

---

### 4. Solo Typing Results

#### Save Typing Result
Saves a completed solo practice run and performs server-side validation on WPM and accuracy.

- **Endpoint**: `POST /api/v1/typing_results`
- **Auth Required**: Yes (`Bearer <token>`)
- **Request Body**:
```json
{
  "typing_result": {
    "snippet_id": "3fa85f64-5717-4562-b3fc-2c963f66afa6",
    "raw_wpm": 78.4,
    "total_keystrokes": 172,
    "correct_chars": 164,
    "error_count": 4,
    "time_taken_seconds": 25.1
  }
}
```

**Response `201 Created`**:
```json
{
  "id": "7b8ac901-1234-5678-9abc-def012345678",
  "user_id": "f47ac10b-58cc-4372-a567-0e02b2c3d479",
  "snippet_id": "3fa85f64-5717-4562-b3fc-2c963f66afa6",
  "wpm": 78.4,
  "accuracy": 95.3,
  "raw_wpm": 78.4,
  "total_keystrokes": 172,
  "correct_chars": 164,
  "error_count": 4,
  "time_taken_seconds": 25.1,
  "created_at": "2026-08-19T10:00:00.000Z"
}
```

---

### 5. Leaderboard

#### Get Global Leaderboard
Retrieves top typing results ordered by WPM descending.

- **Endpoint**: `GET /api/v1/leaderboard`
- **Auth Required**: No
- **Query Parameters**:
  - `language` *(optional, string)*: Filter leaderboard by language.

**Response `200 OK`**:
```json
[
  {
    "id": "7b8ac901-1234-5678-9abc-def012345678",
    "wpm": 124.5,
    "accuracy": 99.2,
    "created_at": "2026-08-19T10:00:00.000Z",
    "user": {
      "id": "f47ac10b-58cc-4372-a567-0e02b2c3d479",
      "username": "CodeMaster",
      "is_guest": false
    },
    "snippet": {
      "id": "3fa85f64-5717-4562-b3fc-2c963f66afa6",
      "title": "Quick Sort",
      "language": "python",
      "difficulty": 4
    }
  }
]
```

---

### 6. Multiplayer Races

#### Create Race Room
Creates a new multiplayer room with a unique 6-character room code.

- **Endpoint**: `POST /api/v1/races`
- **Auth Required**: Yes (`Bearer <token>`)
- **Query / Body Parameters**:
  - `difficulty` *(optional, number)*: Snippet difficulty level (1-5).
  - `language` *(optional, string)*: Target snippet programming language.

**Response `201 Created`**:
```json
{
  "id": "99887766-5544-3322-1100-aabbccddeeff",
  "room_code": "K9X7P2",
  "status": "waiting",
  "snippet_id": "3fa85f64-5717-4562-b3fc-2c963f66afa6",
  "host_id": "f47ac10b-58cc-4372-a567-0e02b2c3d479",
  "snippet": {
    "title": "Fibonacci Generator",
    "language": "javascript",
    "difficulty": 2,
    "char_count": 164,
    "body": "function fibonacci(n) {\n  ..."
  },
  "host": {
    "id": "f47ac10b-58cc-4372-a567-0e02b2c3d479",
    "username": "HostPlayer"
  },
  "race_participants": [
    {
      "id": "11223344-5566-7788-9900-aabbccddeeff",
      "user_id": "f47ac10b-58cc-4372-a567-0e02b2c3d479",
      "current_position": 0,
      "wpm": null,
      "accuracy": null,
      "finished_at": null,
      "user": {
        "id": "f47ac10b-58cc-4372-a567-0e02b2c3d479",
        "username": "HostPlayer"
      }
    }
  ]
}
```

#### Get Race State
Fetches the current state of a race room by room code.

- **Endpoint**: `GET /api/v1/races/:room_code`
- **Auth Required**: Yes (`Bearer <token>`)

#### Join Race Room
Registers the authenticated user as a participant in a waiting race room.

- **Endpoint**: `POST /api/v1/races/:room_code/join`
- **Auth Required**: Yes (`Bearer <token>`)

---

## ⚡ ActionCable WebSocket Interface

### WebSocket Endpoint
```
ws://localhost:3000/cable?token=<token>
```

### Channel Identifier
```json
{
  "channel": "RaceChannel",
  "room_code": "K9X7P2"
}
```

### Channel Actions & Broadcasts

#### 1. Host Starts Race
```javascript
subscription.perform('start_race');
```
**Broadcast Event**:
```json
{
  "action": "race_starting",
  "started_at": "2026-08-19T10:00:05.000Z"
}
```

#### 2. Send Live Typing Progress (Throttled)
```javascript
subscription.perform('update_progress', {
  current_position: 45,
  wpm: 68.2,
  accuracy: 97.5
});
```
**Broadcast Event**:
```json
{
  "action": "progress_updated",
  "user_id": "f47ac10b-58cc-4372-a567-0e02b2c3d479",
  "current_position": 45,
  "wpm": 68.2,
  "accuracy": 97.5
}
```

#### 3. Finish Race
```javascript
subscription.perform('finish_race', {
  total_keystrokes: 172,
  correct_chars: 164,
  error_count: 4,
  time_taken_seconds: 24.8
});
```
**Broadcast Event**:
```json
{
  "action": "player_finished",
  "user_id": "f47ac10b-58cc-4372-a567-0e02b2c3d479",
  "current_position": 164,
  "wpm": 79.4,
  "accuracy": 95.3,
  "finished_at": "2026-08-19T10:00:29.800Z"
}
```

#### 4. Host Requests Rematch
```javascript
subscription.perform('rematch');
```
**Broadcast Event**:
```json
{
  "action": "race_restarted",
  "started_at": "2026-08-19T10:01:05.000Z",
  "snippet": {
    "title": "Quick Sort",
    "language": "python",
    "difficulty": 4,
    "char_count": 284,
    "body": "def quicksort(arr):\n  ..."
  }
}
```
