# BrightMind GitHub Event Ingestion

David Ignacio's (<deignacio@gmail.com>) solution to the BrightMind GitHub Push Event Ingestion coding exercise.

## Related documents

- [CODING_EXERCISE.md](CODING_EXERCISE.md) — original exercise requirements
- [DESIGN.md](DESIGN.md) — architecture, key decisions, and tradeoffs

---

## System overview

A continuously-running Rails service that polls the GitHub public events API every 3 minutes, filters for `PushEvent` items, persists structured event data to PostgreSQL, enriches events with actor and repository metadata, and archives raw JSON payloads and contributor avatars to S3-compatible object storage.

```
GitHub API
    │
    ▼
PollGithubEventsJob          ← runs every 3 min via SolidQueue recurring task
    │  per PushEvent
    ▼
IngestPushEventJob           ← archives raw JSON to S3, enqueues downstream jobs
    ├──▶ FetchActorJob        ← fetches actor from GitHub API, saves avatar to S3
    ├──▶ FetchRepositoryJob   ← fetches repository from GitHub API
    └──▶ SavePushEventJob     ← persists structured PushEvent row to PostgreSQL
```

---

## Starting the system

```sh
docker compose up --build
```

This starts four long-running services:

| Service | Role |
|---|---|
| `web` | Rails API server on port 3000 |
| `worker` | SolidQueue worker — runs all job queues and the recurring poll schedule |
| `db` | PostgreSQL 16 |
| `localstack` | Local S3-compatible object storage (dev only) |

The worker automatically registers the `PollGithubEventsJob` recurring task on startup and fires it every 3 minutes. **No additional trigger is needed** — the system is self-driving once `docker compose up` is running.

---

## Triggering an immediate ingestion cycle

To run one poll cycle right now without waiting for the schedule:

```sh
docker compose --profile tools run --rm ingest
```

This executes `PollGithubEventsJob.perform_now` synchronously. The job fetches all three pages of the GitHub events endpoint, enqueues one `IngestPushEventJob` per PushEvent, and exits. The worker picks up the enqueued jobs and processes them in the background.

---

## Manually enriching actors and repositories

After ingesting events, you can manually trigger enrichment of actor and repository stubs. This is useful when the background worker's enrichment processes are disabled or when you want to control the enrichment rate to respect GitHub's API rate limits:

```sh
# Enrich 1 actor and 1 repository (default)
docker compose --profile tools run --rm enrich

# Enrich 5 actors and 5 repositories
docker compose --profile tools run --rm enrich ENRICH_LIMIT=5

# Enrich up to 20 items at once
ENRICH_LIMIT=20 docker compose --profile tools run --rm enrich
```

The `enrich` command queries for unenriched actor and repository records (those with `enriched: false`) and synchronously processes up to `ENRICH_LIMIT` of each. Each enrichment fetches full metadata from the GitHub API and marks the record as enriched. If fewer than the limit are available, it processes all remaining unenriched items.

**Note:** GitHub's unauthenticated API rate limit is 60 requests/hour. Each enrichment processes one actor and one repository per event, consuming 2 API calls. Set `ENRICH_LIMIT` accordingly to avoid hitting rate limits too quickly.

You can verify enrichment progress via the status API:

```sh
curl http://localhost:3000/status | jq '.pipeline.actors_enriched_total, .pipeline.repositories_enriched_total'
```

---

## Running tests

Run the full test suite (unit + integration):

```sh
docker compose --profile test run --rm test
```

Run only unit tests:

```sh
docker compose --profile test run --rm test-unit
```

Run only integration tests (uses real localstack S3 and PostgreSQL):

```sh
docker compose --profile test run --rm test-integration
```

The test suite covers 117 tests across unit and integration layers. Integration tests use fixture HTTP responses for GitHub API calls and verify real writes to PostgreSQL and localstack S3.

---

## How to verify it's working

### 1. Watch the logs

```sh
docker compose logs -f worker
```

Within 3 minutes of startup (or immediately after `docker compose --profile tools run --rm ingest`) you should see:

```
PollGithubEventsJob: page 1 — 47 PushEvent(s), poll_interval=60s
PollGithubEventsJob: page 2 — 39 PushEvent(s), poll_interval=60s
PollGithubEventsJob: page 3 — 304 Not Modified (ETag matched, no new events)
IngestPushEventJob: event=22249084964 actor=octocat repo=octocat/Hello-World
FetchActorJob: fetching actor=octocat from GitHub API
FetchActorJob: persisted actor=octocat (583231)
FetchRepositoryJob: fetching repo=octocat/Hello-World from GitHub API
FetchRepositoryJob: persisted repo=octocat/Hello-World (1296269)
SavePushEventJob: persisted event=22249084964 ref=refs/heads/master
```

On subsequent polls when actors and repositories are already enriched:

```
FetchActorJob: actor=octocat (583231) — already enriched, skipping fetch
FetchRepositoryJob: repo=octocat/Hello-World (1296269) — already enriched, skipping fetch
```

If the GitHub rate limit is reached, you'll see the pre-flight check fire and the job be discarded (it will run again on the next scheduled poll):

```
GithubApiClient: rate limit — 0/60 remaining, resets at 2026-05-05T04:00:00Z
```

### 2. Check the status API

```sh
curl http://localhost:3000/status | jq
```

A healthy running system looks like:

```json
{
  "pipeline": {
    "events_ingested_total": 47,
    "actors_total": 38,
    "actors_enriched_total": 12,
    "repositories_total": 21,
    "repositories_enriched_total": 9
  },
  "queue": {
    "ready": 0,
    "scheduled": 0,
    "claimed": 3,
    "failed": 0,
    "by_queue": { "default": 0, "enrichment": 0 }
  },
  "workers": {
    "active": 2,
    "stale": 0,
    "processes": [
      { "hostname": "worker-1", "last_heartbeat_at": "2026-05-04T12:00:01Z" }
    ]
  },
  "github_rate_limit": {
    "resource": "core",
    "limit": 60,
    "remaining": 43,
    "resets_at": "2026-05-04T12:05:00Z"
  }
}
```

Key things to check:
- `pipeline.events_ingested_total` grows over time — events are being persisted
- `pipeline.actors_total` and `pipeline.repositories_total` — stubs created at ingest time (includes unenriched)
- `pipeline.actors_enriched_total` and `pipeline.repositories_enriched_total` — fully enriched via the GitHub API
- `workers.active` > 0 — the worker process is alive
- `queue.failed` == 0 — no jobs are stuck in the dead-letter state
- `github_rate_limit.remaining` > 0 — API quota is not exhausted

### 3. Check for failed jobs

```sh
curl http://localhost:3000/status/failures | jq
```

An empty `jobs` array means no failures. If jobs are failing, each entry includes the job class, arguments, error message, and retry count.

### 4. Check system health

```sh
curl http://localhost:3000/health         # shallow: confirms app is up
curl http://localhost:3000/deep_health    # deep: confirms DB, S3, and workers
```

`deep_health` returns `"status": "ok"` when database, both S3 buckets, and at least one worker are all reachable. It returns `"status": "degraded"` with HTTP 503 if any dependency is down.

### 5. How long before results appear

- First events appear within **3 minutes** of startup (first scheduled poll cycle), or immediately after `docker compose run --rm ingest`
- Actor and repository enrichment completes within **seconds** of each ingest job, subject to GitHub's 60 req/hour unauthenticated rate limit
- With a full rate limit budget, a batch of ~180 PushEvents (3 pages × ~60 PushEvents each) produces ~360 enrichment API calls; at 60/hour that takes ~6 minutes to fully enrich

---

## Inspecting state

### PostgreSQL

Open a psql shell:

```sh
docker compose exec db psql -U brightmind -d brightmind_development
```

Key queries:

```sql
-- How many events, actors, and repositories have been ingested
SELECT
  (SELECT COUNT(*) FROM push_events)   AS push_events,
  (SELECT COUNT(*) FROM actors)        AS actors,
  (SELECT COUNT(*) FROM repositories)  AS repositories;

-- Most recent push events
SELECT id, actor_id, repository_id, ref, created_at
FROM push_events
ORDER BY created_at DESC
LIMIT 10;

-- GitHub API rate limit state
SELECT resource, remaining, "limit", to_timestamp(reset) AS resets_at
FROM rate_limit_records;

-- Stored ETags (used for conditional polling)
SELECT endpoint, etag, updated_at FROM etag_records;

-- Any failed jobs (should be empty under normal operation)
SELECT j.class_name, j.queue_name, fe.error, fe.created_at
FROM solid_queue_failed_executions fe
JOIN solid_queue_jobs j ON j.id = fe.job_id
ORDER BY fe.created_at DESC;

-- Active worker processes
SELECT hostname, pid, last_heartbeat_at
FROM solid_queue_processes
WHERE last_heartbeat_at > NOW() - INTERVAL '1 minute';
```

### S3 / localstack

List raw event archives:

```sh
docker compose exec localstack awslocal s3 ls s3://brightmind-ghevents-development/raw_events/PushEvent/ --recursive
```

List contributor avatars:

```sh
docker compose exec localstack awslocal s3 ls s3://brightmind-gheventassets-development/contributor_avatars/
```

Download and inspect a raw event:

```sh
docker compose exec localstack awslocal s3 cp \
  s3://brightmind-ghevents-development/<key> /tmp/event.json && \
  docker compose exec localstack cat /tmp/event.json | python3 -m json.tool
```

---

## Resetting state

Clear all ingested data from PostgreSQL (keeps schema):

```sh
docker compose exec db psql -U brightmind -d brightmind_development -c "
  TRUNCATE push_events, actors, repositories,
           etag_records, rate_limit_records
  RESTART IDENTITY CASCADE;"
```

Clear S3 buckets:

```sh
docker compose exec localstack awslocal s3 rm s3://brightmind-ghevents-development --recursive
docker compose exec localstack awslocal s3 rm s3://brightmind-gheventassets-development --recursive
```

Full reset — wipe the database volume and restart everything from scratch:

```sh
docker compose down -v
docker compose up --build
```

---

## API reference

| Endpoint | Description |
|---|---|
| `GET /health` | Returns `{"status":"ok"}` — confirms the app process is running |
| `GET /deep_health` | Checks database, S3 buckets, and worker liveness; returns `ok` or `degraded` |
| `GET /status` | Full operational overview: pipeline counts, queue depths, worker state, rate limit |
| `GET /status/failures` | Lists up to 50 most recent failed jobs with error details |
