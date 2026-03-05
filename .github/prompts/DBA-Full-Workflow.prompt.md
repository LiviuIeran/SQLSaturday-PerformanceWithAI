---
agent: agent
description: "End-to-end DBA workflow: DatabaseAdministrator analyzes the problem, then DBASolutionChecker executes the fixes and verifies results."
tools: ["stackoverflow-dbhub/execute_sql", "stackoverflow-dbhub/search_objects"]
---

# DBA Full Workflow — Analyze → Fix → Verify

This workflow orchestrates both the **DatabaseAdministrator** and **DBASolutionChecker** agents in sequence. It finds the performance problem, proposes solutions, executes them, and verifies they worked.

## Reference Files

### Phase 1 — Analysis (DatabaseAdministrator)
- #file:../agents/DatabaseAdministrator/instructions.md
- #file:../agents/DatabaseAdministrator/skills/query-analysis.md
- #file:../agents/DatabaseAdministrator/skills/server-performance-analysis.md
- #file:../agents/DatabaseAdministrator/skills/execution-plan-analysis.md
- #file:../agents/DatabaseAdministrator/skills/index-analysis.md
- #file:../agents/DatabaseAdministrator/skills/safety-rules.md
- #file:../agents/DatabaseAdministrator/workflows/scenario1-query-analysis.md
- #file:../agents/DatabaseAdministrator/workflows/scenario2-server-performance.md

### Phase 2 — Fix & Verify (DBASolutionChecker)
- #file:../agents/DBASolutionChecker/instructions.md
- #file:../agents/DBASolutionChecker/skills/solution-execution.md
- #file:../agents/DBASolutionChecker/skills/result-comparison.md
- #file:../agents/DBASolutionChecker/skills/safety-rules.md
- #file:../agents/DBASolutionChecker/workflows/verify-and-fix.md

### Combined Workflow
- #file:../agents/workflows/full-dba-workflow.md

---

## Workflow Overview

```
User Request
    │
    ▼
┌──────────────────────────────────┐
│  PHASE 1: DatabaseAdministrator  │
│  (READ-ONLY Analysis)            │
│                                  │
│  1. Detect scenario (1 or 2)     │
│  2. Create Case folder           │
│  3. Run diagnostic queries       │
│  4. Capture baseline metrics     │
│  5. Analyze execution plans      │
│  6. Check indexes & statistics   │
│  7. Evaluate query rewrites      │
│  8. Write Analysis-Summary.md    │ 
│  9. Generate fix scripts (.sql)  │
└──────────────┬───────────────────┘
               │
               │ Case folder path
               ▼
┌──────────────────────────────────┐
│  PHASE 2: DBASolutionChecker     │
│  (LIMITED Write - Fix & Verify)  │
│                                  │
│  1. Read Case folder files       │
│  2. Understand problem & fixes   │
│  3. Capture fresh baseline       │
│  4. Execute approved fix scripts │
│  5. Clear plan cache             │
│  6. Re-measure performance       │
│  7. Compare before vs. after     │
│  8. Write Verification-Summary   │
└──────────────────────────────────┘
```

## How to Use This Workflow

### For Scenario 1 (Query Analysis)
Provide your query or stored procedure call. Example:

> "Analyze this query for performance problems and fix them:"
> ```sql
> EXEC dbo.Demo1_DashboardQuery @StartDate = '2016-01-01', @EndDate = '2017-12-31';
> ```

### For Scenario 2 (Server Performance)
Simply describe the problem. Example:

> "The server is running slow, investigate and fix the issues."

## Execution Instructions

### Phase 1 — Run as DatabaseAdministrator

**Safety mode: READ-ONLY** — No modifications to the database.

1. **Detect the scenario** from the user's input.
2. **Create the Case folder** (`Requests/Case number X/`).
3. **Follow the appropriate workflow**:
   - Scenario 1 → `.github/agents/DatabaseAdministrator/workflows/scenario1-query-analysis.md`
   - Scenario 2 → `.github/agents/DatabaseAdministrator/workflows/scenario2-server-performance.md`
4. **Evaluate query rewrite opportunities** — This is a mandatory step for Scenario 1. Explicitly assess whether the query can be restructured for better performance (e.g., replacing scalar UDFs, eliminating cursors, rewriting correlated subqueries, fixing SARGability issues). If rewrites are found, generate `Rewritten-Queries.sql`.
5. **Generate all output files** (Analysis-Summary.md, .sql scripts, etc.)
6. **Note the Case folder path** for Phase 2.

### Transition — Handoff to DBASolutionChecker

After Phase 1 completes, transition to Phase 2 by:
1. Noting which Case folder was created.
2. Switching to DBASolutionChecker safety rules (limited write access).
3. Announcing the transition: "Analysis complete. Now switching to solution execution and verification."

### Phase 2 — Run as DBASolutionChecker

**Safety mode: LIMITED WRITE** — Can create indexes, update statistics, alter procedures, change server settings. Cannot drop objects.

1. **Read all files** in the Case folder created in Phase 1.
2. **Follow the verify-and-fix workflow**: `.github/agents/DBASolutionChecker/workflows/verify-and-fix.md`
3. **Execute approved fixes** following `.github/agents/DBASolutionChecker/skills/solution-execution.md`
4. **Compare results** following `.github/agents/DBASolutionChecker/skills/result-comparison.md`
5. **Generate** `Solution-Verification-Summary.md`

### Final Report

After both phases complete, present a unified summary:
- Problem identified (from Phase 1)
- Actions taken (from Phase 2)
- Performance improvement achieved (before/after comparison)
- Remaining items requiring human attention
