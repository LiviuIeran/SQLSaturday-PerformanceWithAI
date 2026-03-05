# Analysis Summary

## Case: Case number 1
## Date: 2026-03-05
## Scenario: 1 — Query / Stored Procedure Analysis

---

## Query Analyzed

```sql
EXEC dbo.Demo1_DashboardQuery @StartDate = '2016-01-01', @EndDate = '2017-12-31';
```

### Stored Procedure Definition

```sql
CREATE PROCEDURE [dbo].[Demo1_DashboardQuery]
    @UserId INT = NULL,
    @StartDate DATETIME = '2020-01-01',
    @EndDate DATETIME = '2024-12-31'
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        TOP 100
        u.DisplayName,
        u.Reputation,
        COUNT(DISTINCT p.Id) as QuestionCount,
        COUNT(DISTINCT c.Id) as CommentCount,
        AVG(CAST(p.Score as FLOAT)) as AvgQuestionScore,
        SUM(CASE WHEN p.AcceptedAnswerId IS NOT NULL THEN 1 ELSE 0 END) as AcceptedAnswers,
        MAX(p.ViewCount) as MaxViews,
        u.CreationDate as UserJoinDate
    FROM dbo.Users u
    LEFT JOIN dbo.Posts p ON u.Id = p.OwnerUserId
        AND p.PostTypeId = 1
        AND p.CreationDate BETWEEN @StartDate AND @EndDate
    LEFT JOIN dbo.Comments c ON p.Id = c.PostId
        AND c.CreationDate BETWEEN @StartDate AND @EndDate
    WHERE u.CreationDate BETWEEN @StartDate AND @EndDate
        AND (@UserId IS NULL OR u.Id = @UserId)
        AND u.Reputation > 100
    GROUP BY u.Id, u.DisplayName, u.Reputation, u.CreationDate
    HAVING COUNT(DISTINCT p.Id) > 0
    ORDER BY COUNT(DISTINCT p.Id) DESC, u.Reputation DESC;
END;
```

---

## Baseline Performance Metrics

| Metric | Value |
|---|---|
| CPU Time | 68,445 ms |
| Elapsed Time | 21,585 ms |
| Total Logical Reads | 16,954,285 pages |
| Total Physical Reads | 14,029,014 pages |
| Memory Grant Requested | 698,896 KB (~682 MB) |
| Memory Grant Used | 59,384 KB (~58 MB) |
| TempDB Spills | 1,016 |
| Rows Returned | 100 |
| Parallelism | Yes (3 branches) |

---

## Tables Involved

| Table | Row Count | Estimated Rows Read | Access Method | Existing Indexes |
|---|---|---|---|---|
| dbo.Users | 8,917,507 | 8,917,507 (full scan) | Clustered Index Scan (PK_Users_Id) | PK_Users_Id (Clustered) only |
| dbo.Posts | 40,700,647 | 40,700,647 (full scan) | Clustered Index Scan (PK_Posts__Id) | PK_Posts__Id (Clustered) only |
| dbo.Comments | 66,432,641 | 66,432,641 (full scan) | Clustered Index Scan (PK_Comments__Id) | PK_Comments__Id (Clustered) only |

**Total rows scanned: ~116 million rows to return 100 rows.**

---

## Problems Identified

### Problem 1 (CRITICAL): Full Clustered Index Scans on All Three Tables

**Evidence**: The execution plan shows all three tables are accessed via Clustered Index Scans, reading every single row in each table. There are zero non-clustered indexes on any of these tables.

- **Users**: Scans 8.9M rows, filters to ~410K (only 4.6% selectivity on CreationDate + Reputation > 100)
- **Posts**: Scans 40.7M rows, filters to ~6.6M (PostTypeId = 1 AND CreationDate range AND OwnerUserId match)
- **Comments**: Scans 66.4M rows, filters to ~19.3M (CreationDate range AND PostId match)

**Impact**: Accounts for the vast majority of the 16.9M logical reads and 21.5 seconds elapsed time.

**Recommended Fix**: Create non-clustered indexes on Posts and Comments (see `Create-Indexes.sql`). The optimizer's missing index suggestions confirm:
- Posts: Index on (OwnerUserId, PostTypeId, CreationDate) INCLUDE (AcceptedAnswerId, Score, ViewCount) — **78.4% impact**
- Posts: Index on (PostTypeId, CreationDate) INCLUDE (AcceptedAnswerId, OwnerUserId, Score, ViewCount) — **77.8% impact**
- Comments: Index on (PostId, CreationDate) — **20.1% impact**
- Comments: Index on (CreationDate) INCLUDE (PostId) — **19.1% impact**

### Problem 2 (HIGH): 1,016 TempDB Spills from Hash Operations

**Evidence**: `total_spills = 1016` from `sys.dm_exec_query_stats`. The plan uses 5 Hash Match operators (joins + aggregates) and 2 Eager Spools. The memory grant of 682 MB was vastly overestimated (only 58 MB used), but individual hash buckets spilled.

**Impact**: TempDB spills force data to be written to and read from disk, significantly increasing IO and elapsed time.

**Recommended Fix**: Proper indexes will change the join strategy from Hash Match to Nested Loops seeks, eliminating most spills. Updated statistics with FULLSCAN will improve cardinality estimates and memory grant accuracy.

### Problem 3 (HIGH): COUNT(DISTINCT) Causing Triple Spool Reads

**Evidence**: The `COUNT(DISTINCT p.Id)` and `COUNT(DISTINCT c.Id)` aggregates force the optimizer to use a complex plan with Eager Spools (Table Spool). The data is materialized once and read 3 times for different aggregate branches, tripling the effective work.

**Impact**: The Eager Spool materializes ~708K rows to tempdb, then is read 3 times for: (1) COUNT DISTINCT Posts, (2) Aggregates (AVG, SUM, MAX), (3) COUNT DISTINCT Comments.

**Recommended Fix**: Rewrite the query to pre-aggregate Posts and Comments separately before joining, eliminating the need for COUNT(DISTINCT). See `Rewritten-Queries.sql`.

### Problem 4 (MEDIUM): Catch-All Predicate Pattern

**Evidence**: `(@UserId IS NULL OR u.Id = @UserId)` is a classic "catch-all query" anti-pattern. When @UserId is NULL (as in our call), the optimizer produces a plan that cannot efficiently seek on UserId.

**Impact**: Prevents the optimizer from choosing optimal index usage for either the NULL or non-NULL case. The plan is compiled for @UserId = NULL (parameter sniffing) and may perform poorly if called later with a specific UserId.

**Recommended Fix**: Rewrite using dynamic SQL or `OPTION (RECOMPILE)` to get an optimal plan for each case. See `Rewritten-Queries.sql`.

### Problem 5 (MEDIUM): Low Sample Rate Auto-Created Statistics

**Evidence**: Auto-created statistics on Posts and Comments use only 0.49-0.57% sample rates:
- `_WA_Sys_00000008_2E1BDC42` (Posts): 0.57% sample (232K of 40.7M rows)
- `_WA_Sys_00000002_24927208` (Comments): 0.49% sample (328K of 66.4M rows)

**Impact**: Low sample rates lead to inaccurate cardinality estimates, which cascade into poor join strategy choices and incorrect memory grants (682 MB requested, 58 MB used).

**Recommended Fix**: Update statistics with FULLSCAN on the key columns. See `Update-Statistics.sql`.

### Problem 6 (LOW): Massive Memory Grant Overestimation

**Evidence**: The query requested 698,896 KB but only used 59,384 KB — a 91.5% overestimation.

**Impact**: Wastes server memory (could block other concurrent queries needing memory grants via RESOURCE_SEMAPHORE waits). Not the root cause of slowness but a symptom of poor cardinality estimates.

**Recommended Fix**: Resolving Problems 1, 3, and 5 will naturally reduce the memory grant.

---

## Recommendations (Ranked by Impact)

| Rank | Fix | Expected Impact | Script |
|---|---|---|---|
| 1 | Create index on Posts (OwnerUserId, PostTypeId, CreationDate) with INCLUDEs | Eliminate Posts Clustered Index Scan (~78% plan cost reduction) | `Create-Indexes.sql` |
| 2 | Create index on Comments (PostId, CreationDate) | Eliminate Comments Clustered Index Scan (~20% plan cost reduction) | `Create-Indexes.sql` |
| 3 | Rewrite query to pre-aggregate and use OPTION(RECOMPILE) | Eliminate triple spool reads, fix catch-all pattern | `Rewritten-Queries.sql` |
| 4 | Update statistics with FULLSCAN | Improve cardinality estimates, reduce memory grant, fix spills | `Update-Statistics.sql` |

---

## Expected Outcomes After All Fixes

- **Elapsed time**: Reduce from ~21s to <2s (>90% improvement)
- **Logical reads**: Reduce from 16.9M to <500K (>97% improvement)
- **TempDB spills**: Eliminate entirely
- **Memory grant**: Drop from 682 MB to <50 MB

---

## Files Created

| File | Purpose |
|---|---|
| `Analysis-Summary.md` | This file |
| `Baseline-ExecutionPlan.sqlplan` | Execution plan for SSMS/ADS visual inspection |
| `Create-Indexes.sql` | Index creation scripts with IF NOT EXISTS guards |
| `Update-Statistics.sql` | Statistics update scripts |
| `Rewritten-Queries.sql` | Optimized stored procedure rewrite |

## Recommended Execution Order

1. `Update-Statistics.sql` — Fix cardinality estimates first
2. `Create-Indexes.sql` — Provide efficient access paths
3. `Rewritten-Queries.sql` — Apply optimized query via ALTER PROCEDURE
4. Clear plan cache: `EXEC sp_recompile 'dbo.Demo1_DashboardQuery';`
5. Re-run query to verify improvements
