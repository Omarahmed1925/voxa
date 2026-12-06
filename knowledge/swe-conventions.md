# SWE Conventions — General Software Best Practices

**Scope**: [all] — applies to any language, any backend, CLI, web, library

---

## Architecture & Code Organization

- **Layered architecture**: Separate concerns into layers (presentation, business logic, data). Data layer must not import presentation; layers depend inward only.
  - **Why**: Prevents tight coupling; makes testing and changes easier; reusable layers across multiple interfaces.
  - **Source(s)**: Clean Architecture (Robert Martin, https://blog.cleancoder.com/uncle-bob/2012/08/13/the-clean-architecture.html), verified 2026-12-05
  - **Scope**: [all]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Single Responsibility Principle**: Each class/function has one reason to change.
  - **Why**: Easier to test, maintain, extend. Reduces side effects of changes.
  - **Source(s)**: SOLID principles (https://en.wikipedia.org/wiki/SOLID), verified 2026-12-05
  - **Scope**: [all]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Dependency Injection**: Pass dependencies through constructors; don't instantiate directly inside classes.
  - **Why**: Easier to test (inject mocks); easier to swap implementations; avoids hidden dependencies.
  - **Source(s)**: Dependency Injection Principles (https://martinfowler.com/articles/injection.html), verified 2026-12-05
  - **Scope**: [all]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Naming & Readability

- **Clear, intent-revealing names**: Variable, function, and class names should explain *why* they exist, not just *what* they do.
  - **Why**: Reduces cognitive load; makes code self-documenting; fewer comments needed.
  - **Source(s)**: Clean Code (Robert Martin), verified 2026-12-05
  - **Scope**: [all]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Consistent naming conventions per language**: Follow the language's idioms (snake_case for Python, camelCase for JavaScript, PascalCase for class names, etc.).
  - **Why**: Reduces cognitive friction; teams expect consistency; linters can enforce it.
  - **Source(s)**: Language-specific style guides (PEP 8 for Python, Airbnb for JS, etc.), verified 2026-12-05
  - **Scope**: [all]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Testing

- **Test all paths**: Write tests for happy path, error cases, and edge cases (boundary values, null/empty input, etc.).
  - **Why**: Catches regressions early; ensures code works as intended in real scenarios.
  - **Source(s)**: Testing Best Practices (https://martinfowler.com/testing/), verified 2026-12-05
  - **Scope**: [all]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Unit test business logic, integration test layers**: Unit tests are fast and focused; integration tests verify layer boundaries work.
  - **Why**: Fast feedback in development; catches integration issues before production.
  - **Source(s)**: Testing Strategy (https://www.martinfowler.com/testing/), verified 2026-12-05
  - **Scope**: [all]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Mock external dependencies**: Don't call real APIs, databases, or file systems in unit tests. Inject mocks. Exception: when a test checks what a library does on real errors (log safety, constraint violations, driver/ORM error mapping), write it as an integration test against the real dependency (e.g., Testcontainers). When a spec states that X never appears in logs, its test table names that integration test (security.md).
  - **Why**: Tests are fast and deterministic; don't fail due to external service outages.
  - **Source(s)**: Unit Testing Best Practices, verified 2026-12-05. Testcontainers, "Instead of H2 database for DAO unit tests that depend on database features that H2 doesn't emulate" and "make good use of mocks for components higher up the stack" (https://java.testcontainers.org/modules/databases/), verified 2026-12-06
  - **Scope**: [all]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-06

---

## Git & Version Control

- **Commit messages are clear and descriptive**: "Add user authentication" is better than "fix stuff".
  - **Why**: Future developers (including yourself) can understand why a change was made by reading history.
  - **Source(s)**: Conventional Commits (https://www.conventionalcommits.org/), verified 2026-12-05
  - **Scope**: [all]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **One logical change per commit**: Don't mix refactoring with bug fixes or feature work.
  - **Why**: Easier to review, easier to revert if needed, cleaner history.
  - **Source(s)**: Git Best Practices, verified 2026-12-05
  - **Scope**: [all]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Never commit secrets** (API keys, passwords, credentials, tokens, database URLs).
  - **Why**: Secrets in git can be recovered even if deleted; treat as permanent breach.
  - **Source(s)**: OWASP Secrets Management (https://owasp.org/), verified 2026-12-05
  - **Scope**: [all] [security]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## API Design

- **REST endpoints follow resource-oriented design**: `/users` (collection), `/users/{id}` (resource), not `/getUser` or `/fetchUserData`.
  - **Why**: Consistent, predictable, easy to understand; standard across the web.
  - **Source(s)**: RESTful API Design (https://restfulapi.net/), verified 2026-12-05
  - **Scope**: [all] [backend]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **HTTP status codes are correct**: 200 for success, 400 for bad request, 401 for auth failure, 403 for forbidden, 404 for not found, 500 for server error.
  - **Why**: Clients can handle responses based on status; standard expectation.
  - **Source(s)**: HTTP Status Codes (https://httpwg.org/specs/rfc7231.html#status.codes), verified 2026-12-05
  - **Scope**: [all] [backend]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **API responses are consistent in format** (all success responses have a `data` field, errors have `error` and `message`).
  - **Why**: Clients can rely on structure; reduces parsing logic.
  - **Source(s)**: API Design Best Practices, verified 2026-12-05
  - **Scope**: [all] [backend]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Documentation

- **README is current and accurate**: Describes what the project does, how to run it locally, and how to run tests.
  - **Why**: New developers can get running in minutes, not hours.
  - **Source(s)**: Good README (https://www.makeareadme.com/), verified 2026-12-05
  - **Scope**: [all]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Code comments explain *why*, not *what***: Self-explanatory code needs no comments. Tricky logic, hacks, and design decisions warrant comments.
  - **Why**: Reduces comment rot; focuses on information code doesn't convey.
  - **Source(s)**: Clean Code (Robert Martin), verified 2026-12-05
  - **Scope**: [all]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Error Handling

- **Never silently swallow exceptions**: Always log or handle them visibly.
  - **Why**: Bugs become invisible; debugging becomes a nightmare.
  - **Source(s)**: Error Handling Best Practices, verified 2026-12-05
  - **Scope**: [all]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Use typed exceptions** (not generic `Exception`): Catch specific errors to handle them appropriately.
  - **Why**: Caller knows what to expect; can handle different errors differently.
  - **Source(s)**: Error Handling (https://en.wikipedia.org/wiki/Exception_handling), verified 2026-12-05
  - **Scope**: [all]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Code Review

- **Every change goes through code review** before merging to main.
  - **Why**: Catches bugs, enforces standards, shares knowledge, reduces bus factor.
  - **Source(s)**: Code Review Best Practices (https://google.github.io/eng-practices/review/), verified 2026-12-05
  - **Scope**: [all]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Reviewers check for correctness, style, security, and testing** — not just code formatting.
  - **Why**: Comprehensive feedback catches real issues, not just style nits.
  - **Source(s)**: Code Review Best Practices, verified 2026-12-05
  - **Scope**: [all]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05
