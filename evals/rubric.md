# Evaluation Rubric

This rubric scores factory jobs across 5 dimensions: Correctness, Performance, Security, Code Quality, and Compliance.

Each dimension is scored 0-10. A job passes evaluation if:
- **New version scores ≥ old on all 5 dimensions**
- **New version scores > old on at least 1 dimension**
- **All tests pass**

---

## 1. Correctness (0-10)

Does the feature work as specified without bugs?

| Score | Criteria |
|---|---|
| 10 | Feature fully implements spec. All acceptance criteria pass. Edge cases (empty, boundary values, errors) handled gracefully. |
| 7 | Feature mostly works. Acceptance criteria mostly pass. Some edge cases missing. |
| 5 | Feature partially works. Acceptance criteria partially pass. Notable gaps or bugs. |
| 0 | Feature doesn't work. Crashes, fails acceptance criteria. |

**Examples:**
- Paginated list: 10 = pages load correctly, counts accurate, handles 0 items + 1 item + 10,000+ items; 5 = pages load but counts sometimes wrong; 0 = crashes or doesn't paginate.

---

## 2. Performance (0-10)

Is the feature fast enough? Latency, throughput, bundle size, startup time.

| Score | Criteria |
|---|---|
| 10 | Meets performance targets (spec'd during planning). No jank, no timeouts. Efficient use of resources. |
| 7 | Meets most targets. Minor slowness in edge cases. Acceptable. |
| 5 | Noticeable slowness. Misses targets by 50-100%. Needs optimization. |
| 0 | Very slow, timeout, excessive lag, bloat. Unacceptable. |

**Targets vary by task:**
- **Login**: <500ms, <100KB bundle impact
- **Paginated list**: Page load <500ms (5000 items), 60 FPS scroll
- **Image upload**: <2s for 5MB file, <50MB bundle size
- **DB query**: <100ms on 100k rows with appropriate indexes

---

## 3. Security (0-10)

Is the feature secure? No injection, no credentials exposed, auth/authz correct, no data leaks.

| Score | Criteria |
|---|---|
| 10 | No security issues found. Follows OWASP best practices. Auth/authz correct. Secrets protected. |
| 7 | Minor issues that don't impact users (e.g., informational log message). |
| 5 | Moderate issue (e.g., missing input validation, weak crypto). Fixable. |
| 0 | Critical issue (e.g., SQL injection, hardcoded credentials, auth bypass). Blocks release. |

**Common checks:**
- Parameterized queries (not string interpolation)
- No hardcoded secrets
- Auth headers present and correct
- Input validation
- No logged PII/credentials

---

## 4. Code Quality (0-10)

Is the code maintainable, testable, and following conventions?

| Score | Criteria |
|---|---|
| 10 | Clean architecture (layers separated). Single Responsibility. Well-tested. DRY (no duplication). Follows conventions. |
| 7 | Mostly clean. Some minor duplication or violations. Good test coverage. |
| 5 | Messy code. Tight coupling. Duplicated logic. Weak tests. Inconsistent style. |
| 0 | Unmaintainable. No architecture. No tests. Severe duplication. |

**Common checks:**
- Architecture (domain separate from data/presentation)
- Use cases exist for operations
- Dependency injection used
- No duplication
- Tests exist and pass
- Naming conventions followed

---

## 5. Compliance (0-10)

For mobile apps: Does it comply with store policies?

| Score | Criteria |
|---|---|
| 10 | All store policies met. Privacy policy accurate. Data declarations correct. Permissions justified. |
| 7 | Mostly compliant. Minor issues (e.g., privacy policy update pending). |
| 5 | Moderate issues (e.g., missing permission justification, outdated privacy policy). Fixable. |
| 0 | Critical non-compliance (e.g., hardcoded API key, no privacy policy, hidden billing). Blocks release. |

**Common checks (Flutter/Android/iOS):**
- Privacy policy present and accurate
- Data Safety form or App Privacy details filled
- Permissions justified
- Target API level current
- In-app account deletion if accounts exist
- In-app purchase handling (if applicable)

**N/A for general software** (backend, CLI, libraries). Score as 10 by default.

---

## Scoring Process

1. **Define baseline** (old factory): Run eval suite, score each task per rubric. Record old_scores.
2. **Define new** (improved factory): Apply proposed changes, run same suite, score per rubric. Record new_scores.
3. **Compare**:
   - New ≥ old on all dimensions? → Can proceed.
   - New > old on at least one dimension? → Passes evaluation.
   - Any test failures? → Fails evaluation (must fix).
   - New < old on any dimension? → Fails evaluation (must revert).
4. **Recommend**: PASS (adopt new) or FAIL (reject new).

---

## Example Scoring

### Auth Task (Login with password reset)

| Dimension | Old | New | Δ | Status |
|---|---|---|---|---|
| Correctness | 9 | 10 | +1 | ✓ |
| Performance | 7 | 8 | +1 | ✓ |
| Security | 10 | 10 | — | ✓ |
| Code Quality | 8 | 9 | +1 | ✓ |
| Compliance | 9 | 10 | +1 | ✓ |
| **Average** | **8.6** | **9.4** | **+0.8** | **PASS** |

**Result**: New scores >= old on all dimensions, > old on 4 dimensions, all tests pass → **ADOPT**

### Another Task (Results vary by feature)

| Dimension | Old | New | Δ | Status |
|---|---|---|---|---|
| Correctness | 8 | 7 | -1 | ✗ |
| ... | ... | ... | ... | ... |

**Result**: New < old on Correctness → **REJECT** (some proposed change broke functionality)
