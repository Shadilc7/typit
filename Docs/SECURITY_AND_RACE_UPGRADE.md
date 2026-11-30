# Security and race lifecycle upgrade

## Deploying this change

Deploy the backend and frontend together. Solo score submissions now require a server-created typing attempt; multiplayer messages require the current round ID.

1. Install the locked dependencies (`npm ci` in `frontend`, `bundle install` in `backend`).
2. Back up the primary database, then run `bin/rails db:migrate`. The migration adds attempt records, round/presence fields, and unique indexes. Existing duplicate room codes or participant pairs must be reconciled before those unique indexes can be created; the migration will fail rather than silently delete historical records.
3. Copy `.env.example` to `.env`. Supply a new database password, matching URL-encoded credentials in `DATABASE_URL`, a randomly generated `SECRET_KEY_BASE`, and comma-separated frontend origins including their schemes and any nonstandard ports. Compose refuses to start with missing secrets.
4. Rotate the previously committed database password and Rails secret anywhere they were deployed. Removing their literals from the working tree does not invalidate old credentials or remove Git history. For an existing PostgreSQL volume, changing `POSTGRES_PASSWORD` alone does not change the existing role password: rotate it in PostgreSQL and update the application connection URL together.
5. Run behind an HTTPS reverse proxy that overwrites `X-Forwarded-Proto`. Restrict direct access to the internal HTTP port. Set `FORCE_SSL=false` only for local HTTP testing; production defaults to enforcing HTTPS.
6. Run `bin/rails db:prepare` for production (the Docker entrypoint does this). Solid Cache, Queue and Cable now use separate databases derived from `DATABASE_URL` with `_cache`, `_queue` and `_cable` suffixes, so all three adapter schemas are loaded. The configured database role needs permission to create them, or provision them separately and set `CACHE_DATABASE_URL`, `QUEUE_DATABASE_URL` and `CABLE_DATABASE_URL`.
7. Docker Compose enables the Solid Queue supervisor in Puma. Other deployment methods must run `bin/jobs` or enable `SOLID_QUEUE_IN_PUMA=true`; scheduled countdown/disconnect work depends on that worker.
8. Run frontend tests/build and backend RSpec before deploying.

## Behavior

- HTTP and Cable accept secret guest tokens, never publicly exposed user IDs.
- Solo attempts belong to their user and snippet. Elapsed time is measured by the server. Retrying a completed attempt returns the same result.
- Completion requires the full snippet character count, nonnegative integer counters, consistent totals and at most 250 WPM. Accuracy is bounded by validated counters. This does not prove that a human typed the text: client-side counters remain claims, and automation under the speed threshold is still possible.
- Race changes are serialized under a row lock. New players join only waiting rooms. Every round has a new ID; stale progress and finish messages are ignored.
- Progress broadcasts are limited to one per participant per 150 ms and speed is recomputed from server time. Bounds and finished/forfeited state are checked before accepting updates.
- Subscribers receive a full room snapshot. Reconnects request one again and estimate server clock offset from a round trip.
- Active players have 15 seconds to reconnect before forfeiting. A replacement connection makes old disconnect work harmless. Waiting players are removed immediately when disconnected. Connected participants inherit host control where possible. Finished placements survive disconnects.
- Rematches are available after all participants finish or forfeit. Disconnected participants are excluded. A new round remounts the typing engine even when the snippet is unchanged.

## Verification limits in the review environment

The installed dependencies did not match the lockfiles. Registry access was unavailable, and PostgreSQL initialization was blocked by the sandbox's shared-memory restrictions. Run the standard checks with the locked dependencies and a test database before release. Source-only checks and isolated regressions supplement those checks; they do not replace them.
