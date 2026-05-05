# GH Post Events Ingestion Design Brief

This document covers the approach to the coding exercise, including the salient decisions and 

## The problem
The ingestion system depends on an external system that we do not control. It must understand and obey the documented API document in order to be a good consumer. The type of data will evolve over time. How downstream users consume the data will also evolve over time. This system must be extensible so that those future use cases are reasonable to support.

## Event access
The system will support the following access patterns:
- Direct access to the table of persisted events
- Direct access to the table of structured actor entities
- Direct access to the table of structured repository entities
- Since raw events and contributor avatars are only needed for audit and debugging, they will be stored in a blob/object store such as s3 (or localstack during development). 

## Proposed Architecture

### Event Ingestion Orchestration

Event Ingestion will occur with the following workflow:
1. Periodically, according to rate limiting feedback given by the GitHub APIs, the Events endpoint will be polled.
    - Errors will follow retry and backoff configuration
    - Responses will go through very light validation and filtering (is valid JSON, is `type` == `PushEvent`)
1. For events that pass filtering criteria, and ingestion task is created on a task queue.
    - If tasks are successfully enqueued for all valid events, record the ETag from the response.
1. Tasks will be processed by workers, removing or completing when done.
    - Failures or timeouts will result in the task being retried
    - A dead letter queue or equivalent will be used after a certain number of retries.

### Polling for Events

A component will poll the GitHub public events API
- the endpoint should be configurable
- the business logic for determining how often polling occurs is dictated by the API documentation (the `x-poll-interval` and `e-tag` headers)

NOTE: rate limit for hitting the main events API is shared with the actor and repository endpoint as well.

### Event Filtering

Only events with `title` == `PushEvent` are processed. Logic will be robust to support future enhancements with a reasonable amount of overhead. Any other event is dropped (or can/should we save the raw data in an archive for future use cases?)

### Task Management

Workers will poll the queue, and perform the desired business logic, and then complete/delete the message. Tasks will be created with the following guidelines

- (possible premature optimization) Try to scope to as few external dependencies as possible, aim for 1-2. This might increase overhead of more tasks per event, but simplifies code, increases testibility, and helps with scaling and error handling
- Remember to either save to the database at the end or enqueue whatever follow up tasks are necessary afterwards
- Be mindful of task handling runtime. Taking too long will result in performing the task multiple times / forever.
- Let's build our tasks with the assumption of "at least once execution" and have appropriate idempotence behavior.

### Enrichment

Events have references to additional entities exposed by the GitHub APIs. Identifiers should be extracted, and these entities should be retrieved and related. There will be a caching layer used during entity resolution to help reduce repeated downloads.

### Persistence

Unless otherwise mentioned, data will be stored in a table in the docker compose postre database.

#### PushEvents

Push events will be stored in postgre table below.

```
CREATE TABLE push_events (
    id TEXT PRIMARY KEY,

    actor_id BIGINT REFERENCES actors(id) NOT NULL,
    repository_id BIGINT REFERENCES repositories(id) NOT NULL,

    created_at TIMESTAMPTZ NOT NULL,

    # these are the main payload fields
    push_id NUMERIC NOT NULL,
    ref TEXT NOT NULL,
    head TEXT NOT NULL,
    before TEXT NOT NULL
)
```

NOTE: actor and repository data for push events are represented as a foreign key relationship to another table. For more info on this normalization, see the key decisions section.

#### Actors

Actor data will be stored in the postgre table below.

```
CREATE TABLE actors (
    id BIGINT PRIMARY KEY,

    login TEXT NOT NULL,
    avatar_url TEXT NOT NULL,

    # including a few fields that are only available from the direct actors entity
    display_login TEXT,
    name TEXT,
    followers NUMERIC NOT NULL,
    following NUMERIC NOT NULL,
    created_at TIMESTAMPTZ NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL
)
```

#### Repositories

Repository data will be stored in the postgre table below

```
CREATE TABLE repositories (
    id BIGINT PRIMARY KEY,

    full_name TEXT NOT NULL,

    # including a few fields that are only available from the direct repositories entity
    name TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL,
    # these fields are exactly the types of information that would change between fetches of the entity. How much do we care?
    forks_count NUMERIC NOT NULL,
    watchers_count NUMERIC NOT NULL,
    stargazers_count NUMERIC NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL
)
```

#### Raw Events

Raw events are only needed for auditing and debugging, and will not be stored in a postgre database, but in a blob store such as S3. Similarly, these events will only be kept for finite amount of time.

- S3 bucket: `BrightMind-GHEvents-{stage}`
- Object Key pattern: `raw_events/{event_type}/{YYYY-MM-DD}/{created_at}-{id}.json`


#### Static Assets

Static assets such as contributor avatars will also be stored in the blob store, but should be subject to the same validity and persistence rules as the parent actor entities. It is not clear what mime-types are supported for the object, but we can make sure that the saved file has the same headers returned.

- S3 bucket `BrightMind-GHEventAssets-{stage}`
- Object Key pattern: `contributor_avatars/{actor_id}`

## Key tradeoffs and assumptions

### Event Persistence

Story 2 asks to persist raw for audit and debug purposes (maybe redrive), and allow the user to query events based on the payload fields. The second requirement intimates that data analysts have access to the postgres database that events are being persisted to. This has a few drawbacks that I would normally discuss with those supplying the requirements.
- We open ourselves up to a significant availability risk if we allow data analysts direct access for querying the same database that the service writes events to. Typically, I would propose that the service be the original source for the events, but any job or query performed by an analyst be performed on a read-only secondary instance, or in an analytics-specific data warehouse or similar environment. Larger read queries can create contention on indexes and cause runtime errors or slowdowns.
- Direct access to the database leaks the internal table structure and schema outside of the service. This causes a strong coupling between the format used by the pipeline to persist the events, and those querying and analyzing the data. This makes underlying schema development or migration difficult, as internal changes run the risk of breaking jobs.
- In order to combat this, a versioned, durable, public schema would need to be created for the database, so that clients could confidently consume the data. I'd much rather choose a different interaction layer between this GitHub events, this system, and our data analysts.

### Associated Entity Caching

For simplicity, we will assume that associated entities do not change their metadata, or more specifically, that the impact of actor or repository metadata changing over the course of this system will be negligible so that we can for now, assume that it is acceptable to fetch only once. As such, a caching layer can be driven by the system of record database table.

Actors and repositories are created as minimal stubs (id + login/name only, `enriched: false`) at event ingest time, so that push events can satisfy foreign key constraints immediately without waiting for enrichment. When the full entity data is fetched from the GitHub API, the record is upserted with all fields and marked `enriched: true`. Subsequent enrichment attempts for the same entity check `enriched: true` before making any API call and skip the fetch if already complete.

If the assumption that entities are stable ever changes, the caching layer can be adjusted to re-fetch entities periodically, and `enriched_at` timestamp can replace the boolean flag to support TTL-based invalidation.

### Associated Entity as separate tables

This decision is slightly influenced by the assumption that associated entities won't drift in meaningful ways over time. If that assumption changes, then this design becomes more complex, but can still work. Largely, the chocie of primary key being the original actor or repository id vs a composite primary key with a version (likely something like updated_at).

Especially as the query pattern for actors or repositories might be completely independent from investigations around push_events, this is more advantageous. For example, identifying a correlation between frequency of push events for a repository with it's star count (granted, which changes), or seeing the contributions of a company across several repositories. 

If we get additional information or requirements, then we can revisit this, but it is a reasonable initial choice.

## Rate limits and durability

- Unauthenticated calls have a rate limit of 60 per hour. This cap is shared across the `core` resource, which applies for `events`, `repository`, and `user` queries.
- If authenticated requests are not an option, we have a prioritization decision: Should we prioritize getting as many events as possible with the request budget, or prioritize associated entities for the events that we do get.
- The "list public events" endpoint includes a maximum of 300 events, resulting in 3 `page`s of maximum 100 `per_page` size.
- For a sample page, out of the 100 events returned, 59 were `PushEvents`
- Another alternative is to just horizontally scale the enrichment job workers onto other hosts with different originating IP addresses.

### Best effort request prioritization
Short of any back and forth with product, we can either attempt to get as many of the actual events as possible, and have enriched data filled in for as many events as possible. In an attempt to provide a "best effort" where we will try not to miss any events, but also try to enrich as many events as possible, we will do the following:
1. There is an additional step to determine what the "max requests per minute" budget is, but for unauthenticated requests, it's a simple 60 minutes / 60 calls -> 1 minute per call.
    - The API also includes a `x-poll-interval`, never go faster than that, but for this exercise, it's moot.
1. Every `3` (`300` max size / `100` page size) minutes, request the `3` pages of the `events` API.
    - All PushEvents will have a "Enrich Event with Actor" and "Enrich Event with Repository" task enqueued
1. If an event page request ever comes back with a `304 Not Modified` response, the rate limit is untouched. Whenever this happens, pop an enrich event task off of the queue and complete it.

### Pre-flight rate limit check

Before every outbound GitHub API call (`get_events`, `get_user`, `get_repo`), the system reads the most recently stored `RateLimitRecord` from the database. If `remaining == 0` and the reset window has not yet passed, a `RateLimitError` is raised immediately without making an HTTP request. This prevents burning retries against a known-exhausted limit. Jobs discard on `RateLimitError` rather than retrying with backoff: `PollGithubEventsJob` runs on a fixed 3-minute schedule so it will naturally retry on the next cycle; enrichment jobs will be re-enqueued for any actors and repositories that appear in subsequent polls.

### Enrichment rate control

Because the 60 req/hour budget is shared between polling (3 calls per cycle) and enrichment (2 calls per unique actor/repo pair), enrichment workers can be disabled at the infrastructure level via `ENRICHMENT_WORKER_PROCESSES=0`. Enrichment can then be run in controlled batches using `docker compose --profile tools run --rm enrich ENRICH_LIMIT=N`, which processes up to N unenriched actors and N unenriched repositories synchronously against the API. This lets operators decide when to spend rate limit budget on enrichment vs. polling.

### Pragmatic caveats

In the fullness of time, this strategy will work, but in practice, there will be more than 300 events per 3 minutes on GitHub such that enrichment tasks will never get consumed. Your best options to mitigate this are:
- Rely on the GitHub policy that the rate limit is keyed off of the request's originating IP address. Create and horizontally scale a dedicated worker pool that only consumes enrich event tasks.
- Authenticated (personal or enterprise) access tokens grant a much larger (5k -> 15k -> ?) requests per hour

## Parking lot, what did we not build
- Operational instrumentation, alarming (typically done in another system)
- Business metrics

## Ingestion Workflow Sequence Diagram

```mermaid
sequenceDiagram
    participant Dispatcher as SolidQueue Dispatcher
    participant PollJob as PollGithubEventsJob
    participant Client as GithubApiClient
    participant GitHub as GitHub API
    participant IngestJob as IngestPushEventJob
    participant ActorJob as FetchActorJob
    participant RepoJob as FetchRepositoryJob
    participant SaveJob as SavePushEventJob
    participant S3
    participant PG as PostgreSQL

    Note over Dispatcher,PollJob: Recurring task — every 3 min (config/recurring.yml)
    Dispatcher->>+PollJob: perform

    loop pages 1..3
        PollJob->>+Client: get_events(page:, etag:)
        Client->>+GitHub: GET /events?page=N [If-None-Match: etag]
        alt 304 Not Modified
            GitHub-->>Client: 304 — rate limit budget preserved
            Note over PollJob: Skip enqueue; workers drain queue with saved budget
        else 200 OK
            GitHub-->>-Client: 200 + x-poll-interval + etag
            Client-->>-PollJob: EventsResponse
        end
    end

    Note over PollJob: Filter events where type == "PushEvent"

    loop each PushEvent
        PollJob-)IngestJob: enqueue(raw_event)
    end

    PollJob->>+PG: EtagRecord.upsert(endpoint:, etag:)
    PG-->>-PollJob: ok
    deactivate PollJob

    Note over IngestJob: Worker picks up job from default queue

    IngestJob->>+PG: Actor.insert(id:, login:, enriched: false) — stub, ON CONFLICT DO NOTHING
    PG-->>-IngestJob: ok
    IngestJob->>+PG: Repository.insert(id:, name:, full_name:, enriched: false) — stub, ON CONFLICT DO NOTHING
    PG-->>-IngestJob: ok

    IngestJob-)ActorJob: enqueue(actor_id:, login:)
    IngestJob-)RepoJob: enqueue(repo_id:, full_name:)
    IngestJob-)SaveJob: enqueue(event_id:, actor_id:, repo_id:, push_id:, ref:, head:, before:)

    IngestJob->>+S3: put_object — raw_events/PushEvent/YYYY-MM-DD/{created_at}-{id}.json
    S3-->>-IngestJob: ok

    Note over ActorJob,RepoJob: Run in parallel on enrichment queue

    alt Actor already enriched
        ActorJob->>+PG: Actor.where(id:, enriched: true).exists?
        PG-->>-ActorJob: true — skip fetch
    else Actor stub exists, not yet enriched
        ActorJob->>+PG: Actor.where(id:, enriched: true).exists?
        PG-->>-ActorJob: false
        ActorJob->>+Client: get_user(login)
        Client->>+GitHub: GET /users/:login
        GitHub-->>-Client: 200 + user JSON
        Client-->>-ActorJob: actor data
        ActorJob->>+GitHub: GET avatar_url
        GitHub-->>-ActorJob: image bytes + Content-Type
        ActorJob->>+S3: put_object — contributor_avatars/{actor_id}
        S3-->>-ActorJob: ok
        ActorJob->>+PG: Actor.upsert(id:, login:, avatar_url:, followers:, following:, enriched: true, ...)
        PG-->>-ActorJob: ok
    end

    alt Repository already enriched
        RepoJob->>+PG: Repository.where(id:, enriched: true).exists?
        PG-->>-RepoJob: true — skip fetch
    else Repository stub exists, not yet enriched
        RepoJob->>+PG: Repository.where(id:, enriched: true).exists?
        PG-->>-RepoJob: false
        RepoJob->>+Client: get_repo(full_name)
        Client->>+GitHub: GET /repos/:owner/:repo
        GitHub-->>-Client: 200 + repo JSON
        Client-->>-RepoJob: repo data
        RepoJob->>+PG: Repository.upsert(id:, full_name:, name:, forks_count:, watchers_count:, enriched: true, ...)
        PG-->>-RepoJob: ok
    end

    Note over SaveJob: Actor and repo stubs already exist — FK constraints satisfied immediately

    SaveJob->>+PG: PushEvent.create!(id:, actor_id:, repo_id:, push_id:, ref:, head:, before:, created_at:)
    PG-->>-SaveJob: ok — or duplicate push_id → discard
```

# Appendices
Below is related data that is included as a reference and for completeness, but is not required reading to understand the overall design.

## GitHub Rate Limiting information

GitHub documentation for rate limiting: https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api?apiVersion=2026-03-10#checking-the-status-of-your-rate-limit

Sample headers from curl
```
x-ratelimit-limit: 60
x-ratelimit-remaining: 57
x-ratelimit-used: 3
x-ratelimit-resource: core
x-ratelimit-reset: 1777442817
```

## GitHub Public Event Schema snippets

### Example Events payload
>   https://docs.github.com/en/rest/activity/events?apiVersion=2026-03-10
>   https://api.github.com/events
```
[
  {
    "id": "22249084947",
    "type": "WatchEvent",
    "actor": {
      "id": 583231,
      "login": "octocat",
      "display_login": "octocat",
      "gravatar_id": "",
      "url": "https://api.github.com/users/octocat",
      "avatar_url": "https://avatars.githubusercontent.com/u/583231?v=4"
    },
    "repo": {
      "id": 1296269,
      "name": "octocat/Hello-World",
      "url": "https://api.github.com/repos/octocat/Hello-World"
    },
    "payload": {
      "action": "started"
    },
    "public": true,
    "created_at": "2022-06-09T12:47:28Z"
  },
  {
    "id": "22249084964",
    "type": "PushEvent",
    "actor": {
      "id": 583231,
      "login": "octocat",
      "display_login": "octocat",
      "gravatar_id": "",
      "url": "https://api.github.com/users/octocat",
      "avatar_url": "https://avatars.githubusercontent.com/u/583231?v=4"
    },
    "repo": {
      "id": 1296269,
      "name": "octocat/Hello-World",
      "url": "https://api.github.com/repos/octocat/Hello-World"
    },
    "payload": {
      "repository_id": 1296269,
      "push_id": 10115855396,
      "ref": "refs/heads/master",
      "head": "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
      "before": "883efe034920928c47fe18598c01249d1a9fdabd"
    },
    "public": true,
    "created_at": "2022-06-07T07:50:26Z"
  }
]
```

### Example Actor payload
The actor `url` resolves to a REST Users -> Get a user (not using their ID) endpoint.
>    https://docs.github.com/en/rest/users/users?apiVersion=2026-03-10#get-a-user
>    https://api.github.com/users/USERNAME
```
{
  "login": "octocat",
  "id": 1,
  "node_id": "MDQ6VXNlcjE=",
  "avatar_url": "https://github.com/images/error/octocat_happy.gif",
  "gravatar_id": "",
  "url": "https://api.github.com/users/octocat",
  "html_url": "https://github.com/octocat",
  "followers_url": "https://api.github.com/users/octocat/followers",
  "following_url": "https://api.github.com/users/octocat/following{/other_user}",
  "gists_url": "https://api.github.com/users/octocat/gists{/gist_id}",
  "starred_url": "https://api.github.com/users/octocat/starred{/owner}{/repo}",
  "subscriptions_url": "https://api.github.com/users/octocat/subscriptions",
  "organizations_url": "https://api.github.com/users/octocat/orgs",
  "repos_url": "https://api.github.com/users/octocat/repos",
  "events_url": "https://api.github.com/users/octocat/events{/privacy}",
  "received_events_url": "https://api.github.com/users/octocat/received_events",
  "type": "User",
  "site_admin": false,
  "name": "monalisa octocat",
  "company": "GitHub",
  "blog": "https://github.com/blog",
  "location": "San Francisco",
  "email": "octocat@github.com",
  "hireable": false,
  "bio": "There once was...",
  "twitter_username": "monatheoctocat",
  "public_repos": 2,
  "public_gists": 1,
  "followers": 20,
  "following": 0,
  "created_at": "2008-01-14T04:33:35Z",
  "updated_at": "2008-01-14T04:33:35Z"
}
```

### Example Repository payload
The repository `url` resolves to the REST Repository -> Get a repository endpoint.
>    https://docs.github.com/en/rest/repos/repos?apiVersion=2026-03-10#get-a-repository
>    https://api.github.com/repos/OWNER/REPO
```
{
  "id": 1296269,
  "node_id": "MDEwOlJlcG9zaXRvcnkxMjk2MjY5",
  "name": "Hello-World",
  "full_name": "octocat/Hello-World",
  "owner": {
    "login": "octocat",
    "id": 1,
    "node_id": "MDQ6VXNlcjE=",
    "avatar_url": "https://github.com/images/error/octocat_happy.gif",
    "gravatar_id": "",
    "url": "https://api.github.com/users/octocat",
    "html_url": "https://github.com/octocat",
    "followers_url": "https://api.github.com/users/octocat/followers",
    "following_url": "https://api.github.com/users/octocat/following{/other_user}",
    "gists_url": "https://api.github.com/users/octocat/gists{/gist_id}",
    "starred_url": "https://api.github.com/users/octocat/starred{/owner}{/repo}",
    "subscriptions_url": "https://api.github.com/users/octocat/subscriptions",
    "organizations_url": "https://api.github.com/users/octocat/orgs",
    "repos_url": "https://api.github.com/users/octocat/repos",
    "events_url": "https://api.github.com/users/octocat/events{/privacy}",
    "received_events_url": "https://api.github.com/users/octocat/received_events",
    "type": "User",
    "site_admin": false
  },
  "private": false,
  "html_url": "https://github.com/octocat/Hello-World",
  "description": "This your first repo!",
  "fork": false,
  "url": "https://api.github.com/repos/octocat/Hello-World",
  "archive_url": "https://api.github.com/repos/octocat/Hello-World/{archive_format}{/ref}",
  "assignees_url": "https://api.github.com/repos/octocat/Hello-World/assignees{/user}",
  "blobs_url": "https://api.github.com/repos/octocat/Hello-World/git/blobs{/sha}",
  "branches_url": "https://api.github.com/repos/octocat/Hello-World/branches{/branch}",
  "collaborators_url": "https://api.github.com/repos/octocat/Hello-World/collaborators{/collaborator}",
  "comments_url": "https://api.github.com/repos/octocat/Hello-World/comments{/number}",
  "commits_url": "https://api.github.com/repos/octocat/Hello-World/commits{/sha}",
  "compare_url": "https://api.github.com/repos/octocat/Hello-World/compare/{base}...{head}",
  "contents_url": "https://api.github.com/repos/octocat/Hello-World/contents/{+path}",
  "contributors_url": "https://api.github.com/repos/octocat/Hello-World/contributors",
  "deployments_url": "https://api.github.com/repos/octocat/Hello-World/deployments",
  "downloads_url": "https://api.github.com/repos/octocat/Hello-World/downloads",
  "events_url": "https://api.github.com/repos/octocat/Hello-World/events",
  "forks_url": "https://api.github.com/repos/octocat/Hello-World/forks",
  "git_commits_url": "https://api.github.com/repos/octocat/Hello-World/git/commits{/sha}",
  "git_refs_url": "https://api.github.com/repos/octocat/Hello-World/git/refs{/sha}",
  "git_tags_url": "https://api.github.com/repos/octocat/Hello-World/git/tags{/sha}",
  "git_url": "git:github.com/octocat/Hello-World.git",
  "issue_comment_url": "https://api.github.com/repos/octocat/Hello-World/issues/comments{/number}",
  "issue_events_url": "https://api.github.com/repos/octocat/Hello-World/issues/events{/number}",
  "issues_url": "https://api.github.com/repos/octocat/Hello-World/issues{/number}",
  "keys_url": "https://api.github.com/repos/octocat/Hello-World/keys{/key_id}",
  "labels_url": "https://api.github.com/repos/octocat/Hello-World/labels{/name}",
  "languages_url": "https://api.github.com/repos/octocat/Hello-World/languages",
  "merges_url": "https://api.github.com/repos/octocat/Hello-World/merges",
  "milestones_url": "https://api.github.com/repos/octocat/Hello-World/milestones{/number}",
  "notifications_url": "https://api.github.com/repos/octocat/Hello-World/notifications{?since,all,participating}",
  "pulls_url": "https://api.github.com/repos/octocat/Hello-World/pulls{/number}",
  "releases_url": "https://api.github.com/repos/octocat/Hello-World/releases{/id}",
  "ssh_url": "git@github.com:octocat/Hello-World.git",
  "stargazers_url": "https://api.github.com/repos/octocat/Hello-World/stargazers",
  "statuses_url": "https://api.github.com/repos/octocat/Hello-World/statuses/{sha}",
  "subscribers_url": "https://api.github.com/repos/octocat/Hello-World/subscribers",
  "subscription_url": "https://api.github.com/repos/octocat/Hello-World/subscription",
  "tags_url": "https://api.github.com/repos/octocat/Hello-World/tags",
  "teams_url": "https://api.github.com/repos/octocat/Hello-World/teams",
  "trees_url": "https://api.github.com/repos/octocat/Hello-World/git/trees{/sha}",
  "clone_url": "https://github.com/octocat/Hello-World.git",
  "mirror_url": "git:git.example.com/octocat/Hello-World",
  "hooks_url": "https://api.github.com/repos/octocat/Hello-World/hooks",
  "svn_url": "https://svn.github.com/octocat/Hello-World",
  "homepage": "https://github.com",
  "forks_count": 9,
  "forks": 9,
  "stargazers_count": 80,
  "watchers_count": 80,
  "watchers": 80,
  "size": 108,
  "default_branch": "master",
  "open_issues_count": 0,
  "open_issues": 0,
  "is_template": false,
  "topics": [
    "octocat",
    "atom",
    "electron",
    "api"
  ],
  "has_issues": true,
  "has_projects": true,
  "has_wiki": true,
  "has_pages": false,
  "has_discussions": false,
  "archived": false,
  "disabled": false,
  "visibility": "public",
  "pushed_at": "2011-01-26T19:06:43Z",
  "created_at": "2011-01-26T19:01:12Z",
  "updated_at": "2011-01-26T19:14:43Z",
  "permissions": {
    "pull": true,
    "push": false,
    "admin": false
  },
  "allow_rebase_merge": true,
  "template_repository": {
    "id": 1296269,
    "node_id": "MDEwOlJlcG9zaXRvcnkxMjk2MjY5",
    "name": "Hello-World-Template",
    "full_name": "octocat/Hello-World-Template",
    "owner": {
      "login": "octocat",
      "id": 1,
      "node_id": "MDQ6VXNlcjE=",
      "avatar_url": "https://github.com/images/error/octocat_happy.gif",
      "gravatar_id": "",
      "url": "https://api.github.com/users/octocat",
      "html_url": "https://github.com/octocat",
      "followers_url": "https://api.github.com/users/octocat/followers",
      "following_url": "https://api.github.com/users/octocat/following{/other_user}",
      "gists_url": "https://api.github.com/users/octocat/gists{/gist_id}",
      "starred_url": "https://api.github.com/users/octocat/starred{/owner}{/repo}",
      "subscriptions_url": "https://api.github.com/users/octocat/subscriptions",
      "organizations_url": "https://api.github.com/users/octocat/orgs",
      "repos_url": "https://api.github.com/users/octocat/repos",
      "events_url": "https://api.github.com/users/octocat/events{/privacy}",
      "received_events_url": "https://api.github.com/users/octocat/received_events",
      "type": "User",
      "site_admin": false
    },
    "private": false,
    "html_url": "https://github.com/octocat/Hello-World-Template",
    "description": "This your first repo!",
    "fork": false,
    "url": "https://api.github.com/repos/octocat/Hello-World-Template",
    "archive_url": "https://api.github.com/repos/octocat/Hello-World-Template/{archive_format}{/ref}",
    "assignees_url": "https://api.github.com/repos/octocat/Hello-World-Template/assignees{/user}",
    "blobs_url": "https://api.github.com/repos/octocat/Hello-World-Template/git/blobs{/sha}",
    "branches_url": "https://api.github.com/repos/octocat/Hello-World-Template/branches{/branch}",
    "collaborators_url": "https://api.github.com/repos/octocat/Hello-World-Template/collaborators{/collaborator}",
    "comments_url": "https://api.github.com/repos/octocat/Hello-World-Template/comments{/number}",
    "commits_url": "https://api.github.com/repos/octocat/Hello-World-Template/commits{/sha}",
    "compare_url": "https://api.github.com/repos/octocat/Hello-World-Template/compare/{base}...{head}",
    "contents_url": "https://api.github.com/repos/octocat/Hello-World-Template/contents/{+path}",
    "contributors_url": "https://api.github.com/repos/octocat/Hello-World-Template/contributors",
    "deployments_url": "https://api.github.com/repos/octocat/Hello-World-Template/deployments",
    "downloads_url": "https://api.github.com/repos/octocat/Hello-World-Template/downloads",
    "events_url": "https://api.github.com/repos/octocat/Hello-World-Template/events",
    "forks_url": "https://api.github.com/repos/octocat/Hello-World-Template/forks",
    "git_commits_url": "https://api.github.com/repos/octocat/Hello-World-Template/git/commits{/sha}",
    "git_refs_url": "https://api.github.com/repos/octocat/Hello-World-Template/git/refs{/sha}",
    "git_tags_url": "https://api.github.com/repos/octocat/Hello-World-Template/git/tags{/sha}",
    "git_url": "git:github.com/octocat/Hello-World-Template.git",
    "issue_comment_url": "https://api.github.com/repos/octocat/Hello-World-Template/issues/comments{/number}",
    "issue_events_url": "https://api.github.com/repos/octocat/Hello-World-Template/issues/events{/number}",
    "issues_url": "https://api.github.com/repos/octocat/Hello-World-Template/issues{/number}",
    "keys_url": "https://api.github.com/repos/octocat/Hello-World-Template/keys{/key_id}",
    "labels_url": "https://api.github.com/repos/octocat/Hello-World-Template/labels{/name}",
    "languages_url": "https://api.github.com/repos/octocat/Hello-World-Template/languages",
    "merges_url": "https://api.github.com/repos/octocat/Hello-World-Template/merges",
    "milestones_url": "https://api.github.com/repos/octocat/Hello-World-Template/milestones{/number}",
    "notifications_url": "https://api.github.com/repos/octocat/Hello-World-Template/notifications{?since,all,participating}",
    "pulls_url": "https://api.github.com/repos/octocat/Hello-World-Template/pulls{/number}",
    "releases_url": "https://api.github.com/repos/octocat/Hello-World-Template/releases{/id}",
    "ssh_url": "git@github.com:octocat/Hello-World-Template.git",
    "stargazers_url": "https://api.github.com/repos/octocat/Hello-World-Template/stargazers",
    "statuses_url": "https://api.github.com/repos/octocat/Hello-World-Template/statuses/{sha}",
    "subscribers_url": "https://api.github.com/repos/octocat/Hello-World-Template/subscribers",
    "subscription_url": "https://api.github.com/repos/octocat/Hello-World-Template/subscription",
    "tags_url": "https://api.github.com/repos/octocat/Hello-World-Template/tags",
    "teams_url": "https://api.github.com/repos/octocat/Hello-World-Template/teams",
    "trees_url": "https://api.github.com/repos/octocat/Hello-World-Template/git/trees{/sha}",
    "clone_url": "https://github.com/octocat/Hello-World-Template.git",
    "mirror_url": "git:git.example.com/octocat/Hello-World-Template",
    "hooks_url": "https://api.github.com/repos/octocat/Hello-World-Template/hooks",
    "svn_url": "https://svn.github.com/octocat/Hello-World-Template",
    "homepage": "https://github.com",
    "language": null,
    "forks": 9,
    "forks_count": 9,
    "stargazers_count": 80,
    "watchers_count": 80,
    "watchers": 80,
    "size": 108,
    "default_branch": "master",
    "open_issues": 0,
    "open_issues_count": 0,
    "is_template": true,
    "license": {
      "key": "mit",
      "name": "MIT License",
      "url": "https://api.github.com/licenses/mit",
      "spdx_id": "MIT",
      "node_id": "MDc6TGljZW5zZW1pdA==",
      "html_url": "https://api.github.com/licenses/mit"
    },
    "topics": [
      "octocat",
      "atom",
      "electron",
      "api"
    ],
    "has_issues": true,
    "has_projects": true,
    "has_wiki": true,
    "has_pages": false,
    "has_downloads": true,
    "archived": false,
    "disabled": false,
    "visibility": "public",
    "pushed_at": "2011-01-26T19:06:43Z",
    "created_at": "2011-01-26T19:01:12Z",
    "updated_at": "2011-01-26T19:14:43Z",
    "permissions": {
      "admin": false,
      "push": false,
      "pull": true
    },
    "allow_rebase_merge": true,
    "temp_clone_token": "ABTLWHOULUVAXGTRYU7OC2876QJ2O",
    "allow_squash_merge": true,
    "allow_auto_merge": false,
    "delete_branch_on_merge": true,
    "allow_merge_commit": true,
    "subscribers_count": 42,
    "network_count": 0
  },
  "temp_clone_token": "ABTLWHOULUVAXGTRYU7OC2876QJ2O",
  "allow_squash_merge": true,
  "allow_auto_merge": false,
  "delete_branch_on_merge": true,
  "allow_merge_commit": true,
  "allow_forking": true,
  "subscribers_count": 42,
  "network_count": 0,
  "license": {
    "key": "mit",
    "name": "MIT License",
    "spdx_id": "MIT",
    "url": "https://api.github.com/licenses/mit",
    "node_id": "MDc6TGljZW5zZW1pdA=="
  },
  "organization": {
    "login": "octocat",
    "id": 1,
    "node_id": "MDQ6VXNlcjE=",
    "avatar_url": "https://github.com/images/error/octocat_happy.gif",
    "gravatar_id": "",
    "url": "https://api.github.com/users/octocat",
    "html_url": "https://github.com/octocat",
    "followers_url": "https://api.github.com/users/octocat/followers",
    "following_url": "https://api.github.com/users/octocat/following{/other_user}",
    "gists_url": "https://api.github.com/users/octocat/gists{/gist_id}",
    "starred_url": "https://api.github.com/users/octocat/starred{/owner}{/repo}",
    "subscriptions_url": "https://api.github.com/users/octocat/subscriptions",
    "organizations_url": "https://api.github.com/users/octocat/orgs",
    "repos_url": "https://api.github.com/users/octocat/repos",
    "events_url": "https://api.github.com/users/octocat/events{/privacy}",
    "received_events_url": "https://api.github.com/users/octocat/received_events",
    "type": "Organization",
    "site_admin": false
  },
  "parent": {
    "id": 1296269,
    "node_id": "MDEwOlJlcG9zaXRvcnkxMjk2MjY5",
    "name": "Hello-World",
    "full_name": "octocat/Hello-World",
    "owner": {
      "login": "octocat",
      "id": 1,
      "node_id": "MDQ6VXNlcjE=",
      "avatar_url": "https://github.com/images/error/octocat_happy.gif",
      "gravatar_id": "",
      "url": "https://api.github.com/users/octocat",
      "html_url": "https://github.com/octocat",
      "followers_url": "https://api.github.com/users/octocat/followers",
      "following_url": "https://api.github.com/users/octocat/following{/other_user}",
      "gists_url": "https://api.github.com/users/octocat/gists{/gist_id}",
      "starred_url": "https://api.github.com/users/octocat/starred{/owner}{/repo}",
      "subscriptions_url": "https://api.github.com/users/octocat/subscriptions",
      "organizations_url": "https://api.github.com/users/octocat/orgs",
      "repos_url": "https://api.github.com/users/octocat/repos",
      "events_url": "https://api.github.com/users/octocat/events{/privacy}",
      "received_events_url": "https://api.github.com/users/octocat/received_events",
      "type": "User",
      "site_admin": false
    },
    "private": false,
    "html_url": "https://github.com/octocat/Hello-World",
    "description": "This your first repo!",
    "fork": false,
    "url": "https://api.github.com/repos/octocat/Hello-World",
    "archive_url": "https://api.github.com/repos/octocat/Hello-World/{archive_format}{/ref}",
    "assignees_url": "https://api.github.com/repos/octocat/Hello-World/assignees{/user}",
    "blobs_url": "https://api.github.com/repos/octocat/Hello-World/git/blobs{/sha}",
    "branches_url": "https://api.github.com/repos/octocat/Hello-World/branches{/branch}",
    "collaborators_url": "https://api.github.com/repos/octocat/Hello-World/collaborators{/collaborator}",
    "comments_url": "https://api.github.com/repos/octocat/Hello-World/comments{/number}",
    "commits_url": "https://api.github.com/repos/octocat/Hello-World/commits{/sha}",
    "compare_url": "https://api.github.com/repos/octocat/Hello-World/compare/{base}...{head}",
    "contents_url": "https://api.github.com/repos/octocat/Hello-World/contents/{+path}",
    "contributors_url": "https://api.github.com/repos/octocat/Hello-World/contributors",
    "deployments_url": "https://api.github.com/repos/octocat/Hello-World/deployments",
    "downloads_url": "https://api.github.com/repos/octocat/Hello-World/downloads",
    "events_url": "https://api.github.com/repos/octocat/Hello-World/events",
    "forks_url": "https://api.github.com/repos/octocat/Hello-World/forks",
    "git_commits_url": "https://api.github.com/repos/octocat/Hello-World/git/commits{/sha}",
    "git_refs_url": "https://api.github.com/repos/octocat/Hello-World/git/refs{/sha}",
    "git_tags_url": "https://api.github.com/repos/octocat/Hello-World/git/tags{/sha}",
    "git_url": "git:github.com/octocat/Hello-World.git",
    "issue_comment_url": "https://api.github.com/repos/octocat/Hello-World/issues/comments{/number}",
    "issue_events_url": "https://api.github.com/repos/octocat/Hello-World/issues/events{/number}",
    "issues_url": "https://api.github.com/repos/octocat/Hello-World/issues{/number}",
    "keys_url": "https://api.github.com/repos/octocat/Hello-World/keys{/key_id}",
    "labels_url": "https://api.github.com/repos/octocat/Hello-World/labels{/name}",
    "languages_url": "https://api.github.com/repos/octocat/Hello-World/languages",
    "merges_url": "https://api.github.com/repos/octocat/Hello-World/merges",
    "milestones_url": "https://api.github.com/repos/octocat/Hello-World/milestones{/number}",
    "notifications_url": "https://api.github.com/repos/octocat/Hello-World/notifications{?since,all,participating}",
    "pulls_url": "https://api.github.com/repos/octocat/Hello-World/pulls{/number}",
    "releases_url": "https://api.github.com/repos/octocat/Hello-World/releases{/id}",
    "ssh_url": "git@github.com:octocat/Hello-World.git",
    "stargazers_url": "https://api.github.com/repos/octocat/Hello-World/stargazers",
    "statuses_url": "https://api.github.com/repos/octocat/Hello-World/statuses/{sha}",
    "subscribers_url": "https://api.github.com/repos/octocat/Hello-World/subscribers",
    "subscription_url": "https://api.github.com/repos/octocat/Hello-World/subscription",
    "tags_url": "https://api.github.com/repos/octocat/Hello-World/tags",
    "teams_url": "https://api.github.com/repos/octocat/Hello-World/teams",
    "trees_url": "https://api.github.com/repos/octocat/Hello-World/git/trees{/sha}",
    "clone_url": "https://github.com/octocat/Hello-World.git",
    "mirror_url": "git:git.example.com/octocat/Hello-World",
    "hooks_url": "https://api.github.com/repos/octocat/Hello-World/hooks",
    "svn_url": "https://svn.github.com/octocat/Hello-World",
    "homepage": "https://github.com",
    "language": null,
    "forks_count": 9,
    "stargazers_count": 80,
    "watchers_count": 80,
    "size": 108,
    "default_branch": "master",
    "open_issues_count": 0,
    "is_template": true,
    "topics": [
      "octocat",
      "atom",
      "electron",
      "api"
    ],
    "has_issues": true,
    "has_projects": true,
    "has_wiki": true,
    "has_pages": false,
    "has_downloads": true,
    "archived": false,
    "disabled": false,
    "visibility": "public",
    "pushed_at": "2011-01-26T19:06:43Z",
    "created_at": "2011-01-26T19:01:12Z",
    "updated_at": "2011-01-26T19:14:43Z",
    "permissions": {
      "admin": false,
      "push": false,
      "pull": true
    },
    "allow_rebase_merge": true,
    "temp_clone_token": "ABTLWHOULUVAXGTRYU7OC2876QJ2O",
    "allow_squash_merge": true,
    "allow_auto_merge": false,
    "delete_branch_on_merge": true,
    "allow_merge_commit": true,
    "subscribers_count": 42,
    "network_count": 0,
    "license": {
      "key": "mit",
      "name": "MIT License",
      "url": "https://api.github.com/licenses/mit",
      "spdx_id": "MIT",
      "node_id": "MDc6TGljZW5zZW1pdA==",
      "html_url": "https://api.github.com/licenses/mit"
    },
    "forks": 1,
    "open_issues": 1,
    "watchers": 1
  },
  "source": {
    "id": 1296269,
    "node_id": "MDEwOlJlcG9zaXRvcnkxMjk2MjY5",
    "name": "Hello-World",
    "full_name": "octocat/Hello-World",
    "owner": {
      "login": "octocat",
      "id": 1,
      "node_id": "MDQ6VXNlcjE=",
      "avatar_url": "https://github.com/images/error/octocat_happy.gif",
      "gravatar_id": "",
      "url": "https://api.github.com/users/octocat",
      "html_url": "https://github.com/octocat",
      "followers_url": "https://api.github.com/users/octocat/followers",
      "following_url": "https://api.github.com/users/octocat/following{/other_user}",
      "gists_url": "https://api.github.com/users/octocat/gists{/gist_id}",
      "starred_url": "https://api.github.com/users/octocat/starred{/owner}{/repo}",
      "subscriptions_url": "https://api.github.com/users/octocat/subscriptions",
      "organizations_url": "https://api.github.com/users/octocat/orgs",
      "repos_url": "https://api.github.com/users/octocat/repos",
      "events_url": "https://api.github.com/users/octocat/events{/privacy}",
      "received_events_url": "https://api.github.com/users/octocat/received_events",
      "type": "User",
      "site_admin": false
    },
    "private": false,
    "html_url": "https://github.com/octocat/Hello-World",
    "description": "This your first repo!",
    "fork": false,
    "url": "https://api.github.com/repos/octocat/Hello-World",
    "archive_url": "https://api.github.com/repos/octocat/Hello-World/{archive_format}{/ref}",
    "assignees_url": "https://api.github.com/repos/octocat/Hello-World/assignees{/user}",
    "blobs_url": "https://api.github.com/repos/octocat/Hello-World/git/blobs{/sha}",
    "branches_url": "https://api.github.com/repos/octocat/Hello-World/branches{/branch}",
    "collaborators_url": "https://api.github.com/repos/octocat/Hello-World/collaborators{/collaborator}",
    "comments_url": "https://api.github.com/repos/octocat/Hello-World/comments{/number}",
    "commits_url": "https://api.github.com/repos/octocat/Hello-World/commits{/sha}",
    "compare_url": "https://api.github.com/repos/octocat/Hello-World/compare/{base}...{head}",
    "contents_url": "https://api.github.com/repos/octocat/Hello-World/contents/{+path}",
    "contributors_url": "https://api.github.com/repos/octocat/Hello-World/contributors",
    "deployments_url": "https://api.github.com/repos/octocat/Hello-World/deployments",
    "downloads_url": "https://api.github.com/repos/octocat/Hello-World/downloads",
    "events_url": "https://api.github.com/repos/octocat/Hello-World/events",
    "forks_url": "https://api.github.com/repos/octocat/Hello-World/forks",
    "git_commits_url": "https://api.github.com/repos/octocat/Hello-World/git/commits{/sha}",
    "git_refs_url": "https://api.github.com/repos/octocat/Hello-World/git/refs{/sha}",
    "git_tags_url": "https://api.github.com/repos/octocat/Hello-World/git/tags{/sha}",
    "git_url": "git:github.com/octocat/Hello-World.git",
    "issue_comment_url": "https://api.github.com/repos/octocat/Hello-World/issues/comments{/number}",
    "issue_events_url": "https://api.github.com/repos/octocat/Hello-World/issues/events{/number}",
    "issues_url": "https://api.github.com/repos/octocat/Hello-World/issues{/number}",
    "keys_url": "https://api.github.com/repos/octocat/Hello-World/keys{/key_id}",
    "labels_url": "https://api.github.com/repos/octocat/Hello-World/labels{/name}",
    "languages_url": "https://api.github.com/repos/octocat/Hello-World/languages",
    "merges_url": "https://api.github.com/repos/octocat/Hello-World/merges",
    "milestones_url": "https://api.github.com/repos/octocat/Hello-World/milestones{/number}",
    "notifications_url": "https://api.github.com/repos/octocat/Hello-World/notifications{?since,all,participating}",
    "pulls_url": "https://api.github.com/repos/octocat/Hello-World/pulls{/number}",
    "releases_url": "https://api.github.com/repos/octocat/Hello-World/releases{/id}",
    "ssh_url": "git@github.com:octocat/Hello-World.git",
    "stargazers_url": "https://api.github.com/repos/octocat/Hello-World/stargazers",
    "statuses_url": "https://api.github.com/repos/octocat/Hello-World/statuses/{sha}",
    "subscribers_url": "https://api.github.com/repos/octocat/Hello-World/subscribers",
    "subscription_url": "https://api.github.com/repos/octocat/Hello-World/subscription",
    "tags_url": "https://api.github.com/repos/octocat/Hello-World/tags",
    "teams_url": "https://api.github.com/repos/octocat/Hello-World/teams",
    "trees_url": "https://api.github.com/repos/octocat/Hello-World/git/trees{/sha}",
    "clone_url": "https://github.com/octocat/Hello-World.git",
    "mirror_url": "git:git.example.com/octocat/Hello-World",
    "hooks_url": "https://api.github.com/repos/octocat/Hello-World/hooks",
    "svn_url": "https://svn.github.com/octocat/Hello-World",
    "homepage": "https://github.com",
    "forks_count": 9,
    "stargazers_count": 80,
    "watchers_count": 80,
    "size": 108,
    "default_branch": "master",
    "open_issues_count": 0,
    "is_template": true,
    "topics": [
      "octocat",
      "atom",
      "electron",
      "api"
    ],
    "has_issues": true,
    "has_projects": true,
    "has_wiki": true,
    "has_pages": false,
    "has_downloads": true,
    "archived": false,
    "disabled": false,
    "visibility": "public",
    "pushed_at": "2011-01-26T19:06:43Z",
    "created_at": "2011-01-26T19:01:12Z",
    "updated_at": "2011-01-26T19:14:43Z",
    "permissions": {
      "admin": false,
      "push": false,
      "pull": true
    },
    "allow_rebase_merge": true,
    "temp_clone_token": "ABTLWHOULUVAXGTRYU7OC2876QJ2O",
    "allow_squash_merge": true,
    "allow_auto_merge": false,
    "delete_branch_on_merge": true,
    "allow_merge_commit": true,
    "subscribers_count": 42,
    "network_count": 0,
    "license": {
      "key": "mit",
      "name": "MIT License",
      "url": "https://api.github.com/licenses/mit",
      "spdx_id": "MIT",
      "node_id": "MDc6TGljZW5zZW1pdA==",
      "html_url": "https://api.github.com/licenses/mit"
    },
    "forks": 1,
    "open_issues": 1,
    "watchers": 1,
    "security_and_analysis": {
      "advanced_security": {
        "status": "enabled"
      },
      "secret_scanning": {
        "status": "enabled"
      },
      "secret_scanning_push_protection": {
        "status": "disabled"
      },
      "secret_scanning_non_provider_patterns": {
        "status": "disabled"
      },
      "secret_scanning_delegated_bypass": {
        "status": "disabled"
      },
      "secret_scanning_delegated_alert_dismissal": {
        "status": "disabled"
      }
    }
  }
}
```
