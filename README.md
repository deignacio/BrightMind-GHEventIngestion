# BrightMind GitHub Event Ingestion

This repository is David Ignacio's <deignacio@gmail.com> response for the BrightMind Github Push Event Ingestion coding exercise.

## Coding Exercise Context

The following sections are taken from the original coding exercise document, brought into the repository to simplify validation and verification of the solution.

### Business Context

Our organization wants better visibility into GitHub activity so we can analyze repository usage and contributor behavior over time.
We are building an internal service that ingests GitHub Push events, enriches them with related data, and stores them in a way that supports future querying and analysis.
This service is expected to run unattended and behave predictably under both normal and failure conditions.

### Technical Requirements

- Preferred framework: Ruby on Rails
- Required runtime: Docker + Docker Compose
- System of record: PostgreSQL

### Github API Usage (Important)

You should ingest events from https://api.github.com/events
- You should *not* use an authenticated GitHub token.

We expect your system to:
- Be aware of rate limits
- Behave predictably when limits are reached
- Avoid unnecessary or wasteful polling

### Deliverables
Your submission should include:
- A runnable, containerized system
- A **design brief** (1-2 pages max) covering:
    - How you understood the problem
    - Proposed architecture
    - Key tradeoffs and assumptions
    - How you handled rate limits and durability
    - What you intentionally did *not* build
- A README explaining:
    - How to start the system
    - How to run ingestion
    - How to run tests (if included)
    - How to verify the system is working

### Core User Stories
Expected for All Candidates

#### Story 1: Ingest GitHub Push Events

##### As a data consumer
I want GitHub Push activity ingested 
So that it can be analyzed later.

##### Acceptance Criteria
- Events are ingested from the GitHub Public Events API or deterministic equivalent
- Only PushEvent items are processed
- Each event is persisted durably
- Events can be uniquely identified and inspected later
- Ingestion is repeatable or continuous

#### Story 2: Persist Raw and Structured Data

##### As an analyst
I want key push attributes stored in a structured form 
So that I can query them without parsing raw JSON

##### Acceptance Criteria
- Raw event payloads are retained for audit / debug purposes
- At minimum, the following field are queryable without JSON parsing:
    - repository identifier
    - push identifier
    - ref
    - head
    - before
- Data modeling choices are documented at a high level

#### Story 3: Enrich Push Events

##### As a data consumer
I want push events enriched with related actor and repository data
So that I can better understand contributors and repositories

##### Acceptance Criteria
- Actor and repository data are retrieved using URLs provided in the event payload (or fixture equivalents)
- Enriched data is persisted durably
- The solution avoids obviously unnecessary repeated fetches
- The approach is explained in the design brief

#### Story 4: Operability and Observability

##### As an operator
I want the service to be observable and resilient
So that I can understand what it’s doing and diagnose issues.

##### Acceptance Criteria
- Logs clearly indicate:
    - ingestion behavior
    - successful processing
    - failures and retries
- Malformed or unexpected data is handled gracefully
- The service does not crash-loop on transient failures

#### Optional Extensions

##### Extension A: Rate Limiting & Fan-Out Control
- Control API request amplification
- Explain behavior under rate limiting
- Optional: background or non-blocking processing

##### Extension B: Idempotency & Restart Safety
- Address duplicate events and restarts
- Prevent unbounded growth or corruption
- Explain tradeoffs

##### Extension C: Object Storage
- Store contributor avatars or raw events in object storage
- Persist durable references
- Avoid unnecessary re-downloads
- Demonstrate bounded or temporary storage behavior

##### Extension D: Testing Strategy
- Unit tests for key logic
- Integration or end-to-end tests
- Explain what you chose to test and why

### Reviewer Experience Requirements
Your repository must run from a clean checkout using commands equivalent to:
1. Start the system
    ```
    docker compose up --build
    ```
1. Run Ingestion
    ```
    docker compose run --rm <ingest>
    ```
1. Run Tests (if included)
    ```
    docker compose run --rm test
    ```

#### Logging
- Logs must be written to stdout/stderr
- docker compose logs -f should clearly show system behavior

#### Verification (Required in README)
Include a “How to verify it’s working” section that explains:
- What logs to expect
- What database tables or records to check
- How long the system should run before results appear
