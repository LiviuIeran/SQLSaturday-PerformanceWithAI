---
copilot-file: workflow
scope: shared
workflow: full-dba-workflow
---

# Full DBA Workflow — Analyze → Fix → Verify

## Purpose

Define a deterministic handoff between:
- **DatabaseAdministrator** (read-only analysis)
- **DBASolutionChecker** (limited-write execution + verification)

## Phase 1 — DatabaseAdministrator (Read-Only)

1. Detect scenario:
   - Scenario 1: specific query/procedure analysis
   - Scenario 2: server slowness investigation
2. Create `Requests/Case number X/` using the next sequential number.
3. Capture baseline evidence (runtime, reads/writes, plans, waits).
4. Evaluate query rewrite opportunities (mandatory for Scenario 1) — assess whether the query can be restructured for better performance (e.g., scalar UDF replacement, cursor elimination, correlated subquery rewrites, SARGability fixes).
5. Produce analysis and scripts without executing modifications.

### Phase 1 Outputs

- `Analysis-Summary.md` or `Server-Performance-Summary.md`
- `Create-Indexes.sql` (must use `IF NOT EXISTS`)
- `Update-Statistics.sql`
- `Rewritten-Queries.sql` (if needed)
- `Additional-Fixes.sql` (if needed)
- `Manual-Changes.md` (if needed)
- `Drop-Indexes.sql` may be generated as recommendation context only

## Handoff Contract

Before handoff, Phase 1 must include:
- Exact baseline metrics and collection method
- Problem statements tied to measured evidence
- Executable scripts and intended execution order
- Explicit expected outcomes

## Phase 2 — DBASolutionChecker (Limited Write)

1. Read all files in `Requests/Case number X/`.
2. Capture a fresh pre-fix baseline.
3. Execute only allowed operations.
4. Re-run the same diagnostics.
5. Compare before/after and create verification summary.

### Allowed Operations

- `CREATE INDEX` (guarded)
- `UPDATE STATISTICS`
- `ALTER PROCEDURE`
- `sp_configure` + `RECONFIGURE`
- plan recompilation commands used for verification

### Forbidden Operations

- Any `DROP`
- Data modification (`INSERT`, `UPDATE`, `DELETE`, `MERGE`)
- `ALTER TABLE`, `CREATE TABLE`

## Verification Requirements

### Scenario 1

Compare at minimum:
- runtime
- logical reads
- writes
- execution plan changes

### Scenario 2

Compare metrics based on diagnosed bottleneck category:
- waits
- CPU pressure
- memory pressure
- blocking
- tempdb contention

## Final Output

Create `Solution-Verification-Summary.md` in the same case folder including:
- scripts executed (in order)
- before vs after metrics
- pass/fail conclusion
- remaining issues and next steps
