# Backend Performance Best Practices

**Scope**: [backend] [performance]

---

## HTTP & Caching

- **Set HTTP Cache-Control headers appropriately**: immutable for versioned assets, public for cacheable responses, private for user-specific, no-cache to revalidate.
  - **Why**: Reduces bandwidth; speeds up repeated requests; reduces server load.
  - **Source(s)**: HTTP Caching (https://httpwg.org/specs/rfc7234.html), verified 2026-12-05
  - **Scope**: [backend] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Use ETags or Last-Modified for conditional requests**: Allow clients to check if content changed before re-downloading.
  - **Why**: Saves bandwidth for unchanged resources.
  - **Source(s)**: HTTP Conditional Requests (https://httpwg.org/specs/rfc7232.html), verified 2026-12-05
  - **Scope**: [backend] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Compress responses with gzip or brotli**: Most HTTP clients support it; set `Content-Encoding: gzip`.
  - **Why**: Reduces payload size by 60-80%; faster network transfer.
  - **Source(s)**: HTTP Compression (https://httpwg.org/specs/rfc7230.html#compression.codings), verified 2026-12-05
  - **Scope**: [backend] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Pagination & Bounded Queries

- **Paginate all list endpoints**: Every endpoint that returns multiple items must support pagination with configurable limit and offset (or cursor-based).
  - **Why**: Prevents N+1, unbounded memory, timeouts as data grows; allows incremental loading in UIs.
  - **Source(s)**: REST API Best Practices (https://restfulapi.net/pagination/), verified 2026-12-05
  - **Scope**: [backend] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Set sensible default and maximum limits**: Default to 20-50 items, max 100-200. Prevent clients from asking for 1 million items.
  - **Why**: Protects server from abuse; ensures latency stays acceptable.
  - **Source(s)**: API Rate Limiting (https://www.aha.io/roadmapping/guide/release-management/what-is-api-rate-limiting), verified 2026-12-05
  - **Scope**: [backend] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Use cursor-based pagination for large datasets**: Offset-based pagination is slow on huge tables; cursors are O(1).
  - **Why**: Keeps query time constant even on billion-row tables.
  - **Source(s)**: Pagination Strategies (https://use-the-index-luke.com/), verified 2026-12-05
  - **Scope**: [backend] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## N+1 Query Prevention

- **Eagerly load related data in a single query**: Don't loop over results and query for each row. Use JOIN or batch queries.
  - **Why**: Reduces database round trips from N to 1; huge latency improvement.
  - **Source(s)**: SQL Query Optimization (https://use-the-index-luke.com/), verified 2026-12-05
  - **Scope**: [backend] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Use query prefetching / eager loading in ORMs**: Most ORMs have `.include()` or `.prefetch_related()` to eagerly load related objects.
  - **Why**: Prevents N+1 at the ORM level.
  - **Source(s)**: ORM Best Practices (Django: https://docs.djangoproject.com/en/stable/ref/models/querysets/#prefetch-related), verified 2026-12-05
  - **Scope**: [backend] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Caching Strategy

- **Use a cache layer (Redis, Memcached) for frequently accessed, expensive computations**: User profiles, session data, API responses that don't change often.
  - **Why**: Reduces database load; dramatically speeds up hot requests.
  - **Source(s)**: Caching Strategies (https://redis.io/), verified 2026-12-05
  - **Scope**: [backend] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Cache invalidation on write**: When data changes, invalidate the cache for that resource.
  - **Why**: Prevents stale data being served.
  - **Source(s)**: Cache Invalidation (https://martinfowler.com/bliki/TwoHardThings.html), verified 2026-12-05
  - **Scope**: [backend] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Set reasonable TTLs** (5-60 minutes for user-specific data, 1-24 hours for static): Balance freshness vs. cache hit rate.
  - **Why**: Prevents stale data while maximizing cache efficiency.
  - **Source(s)**: Caching Best Practices, verified 2026-12-05
  - **Scope**: [backend] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Async & Background Jobs

- **Move slow operations to background jobs**: Email, image processing, heavy computation. Don't do them in HTTP request.
  - **Why**: Keeps response time fast; prevents timeouts.
  - **Source(s)**: Task Queues (Celery: https://docs.celeryproject.org/), verified 2026-12-05
  - **Scope**: [backend] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Use a job queue with retry logic**: If a job fails, retry automatically with exponential backoff.
  - **Why**: Handles transient failures; ensures data eventually reaches its destination.
  - **Source(s)**: Task Queues, verified 2026-12-05
  - **Scope**: [backend] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Connection Management

- **Use connection pooling for databases**: Reuse connections instead of creating new ones for each request.
  - **Why**: Reduces overhead; prevents exhausting database connection limits.
  - **Source(s)**: Connection Pooling (https://en.wikipedia.org/wiki/Connection_pool), verified 2026-12-05
  - **Scope**: [backend] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Set connection timeouts**: Both connect and idle timeouts. Close idle connections after 5-10 minutes.
  - **Why**: Prevents resource leaks; frees up database connections.
  - **Source(s)**: PostgreSQL Connection Limits (https://www.postgresql.org/docs/current/runtime-config-connection.html), verified 2026-12-05
  - **Scope**: [backend] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Load Testing & Monitoring

- **Load test before production**: Use tools like Apache Bench, Locust, or k6 to simulate realistic traffic.
  - **Why**: Catches performance bottlenecks before users hit them.
  - **Source(s)**: Load Testing Best Practices (https://locust.io/), verified 2026-12-05
  - **Scope**: [backend] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Monitor latency and error rates in production**: Use APM tools (DataDog, New Relic, etc.) to track p50, p95, p99 latencies.
  - **Why**: Early warning of degradation; helps identify bottlenecks.
  - **Source(s)**: APM Best Practices, verified 2026-12-05
  - **Scope**: [backend] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05
