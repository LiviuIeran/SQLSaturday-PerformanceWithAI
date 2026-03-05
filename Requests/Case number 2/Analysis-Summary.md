# Case 2 — Query Performance Analysis

## Query Under Analysis

```sql
SELECT 
    p.PostTypeId,
    MONTH(p.CreationDate) AS PostMonth,
    COUNT(*)             AS TotalVotes,
    SUM(v.BountyAmount)  AS TotalBounty,
    AVG(p.Score)         AS AvgScore
FROM dbo.Votes v
    INNER JOIN dbo.Posts p ON p.Id = v.PostId
WHERE v.CreationDate >= '2015-01-01'
  AND v.CreationDate <  '2015-07-01'
GROUP BY p.PostTypeId, MONTH(p.CreationDate)
ORDER BY PostMonth DESC, TotalVotes DESC;
```

**Source file**: `SSMSFiles/SQLQueryDemo2.sql`

---

## Baseline Performance

| Metric | Value |
|---|---|
| **CPU Time** | 17,372 ms |
| **Elapsed Time** | 17,373 ms |
| **Logical Reads** | 891,726 pages (~6.96 GB) |
| **Physical Reads** | 888,309 pages (~6.94 GB) |
| **Rows Returned** | 48 |
| **Execution Count** | 1 |

---

## Tables Involved

| Table | Total Rows | Size | Rows Matching Filter | Access Method |
|---|---|---|---|---|
| `dbo.Votes` | 150,784,380 | 5,424 MB | 10,602,588 (7%) | **Clustered Index Scan** (PK_Votes__Id) — full scan of 150.8M rows |
| `dbo.Posts` | 40,700,647 | 105,535 MB | 40,700,647 (100%) | **Index Scan** (IX_Posts_OwnerUserId_PostTypeId_CreationDate) — full scan |

---

## Execution Plan Summary

| Operator | Physical Op | Estimated Rows | Cost | % of Total |
|---|---|---|---|---|
| Node 4 | **Clustered Index Scan** (Votes) | 9,927,060 (read 150.8M) | 678.22 | 30.1% |
| Node 6 | **Index Scan** (Posts) | 40,700,647 | 190.43 | 8.5% |
| Node 3 | **Hash Match** (Inner Join) | 9,927,060 | 1,178.99 | 52.4% |
| Node 2 | **Hash Match** (Aggregate) | 74 | 66.32 | 2.9% |
| Node 0 | **Sort** (ORDER BY) | 74 | 0.01 | ~0% |
| **Total** | | | **2,250.73** | |

**Plan characteristics**:
- `NonParallelPlanReason = "MaxDOPSetToOne"` — forced single-threaded execution
- Cardinality Estimation Model: 130
- Memory Grant Requested: ~2,091 MB (serial desired)

---

## Existing Indexes

### dbo.Votes (1 index)

| Index | Type | Key Columns | Included Columns |
|---|---|---|---|
| `PK_Votes__Id` | Clustered, Unique, PK | Id | — |

### dbo.Posts (2 indexes)

| Index | Type | Key Columns | Included Columns |
|---|---|---|---|
| `PK_Posts__Id` | Clustered, Unique, PK | Id | — |
| `IX_Posts_OwnerUserId_PostTypeId_CreationDate` | Nonclustered | OwnerUserId, PostTypeId, CreationDate | AcceptedAnswerId, Score, ViewCount |

---

## Problems Identified

### Problem 1 — Clustered Index Scan on Votes (CRITICAL)

**Evidence**: The Votes table has no index on `CreationDate`. The optimizer must perform a **full clustered index scan** of all 150,784,380 rows to apply the filter `CreationDate >= '2015-01-01' AND CreationDate < '2015-07-01'`, returning only 10,602,588 rows (7% of the table).

**Impact**: 678.22 subtree cost (30.1% of total). This is the primary contributor to the 891,726 logical reads and 17.4 seconds elapsed time.

**Optimizer recommendation**: The execution plan includes a missing index suggestion:
> `CREATE INDEX ON [dbo].[Votes] ([CreationDate]) INCLUDE ([PostId], [BountyAmount])` — estimated 30.46% impact.

---

### Problem 2 — Index Scan on Posts (HIGH)

**Evidence**: The `IX_Posts_OwnerUserId_PostTypeId_CreationDate` index is being **scanned** (not seeked) because its leading key column (`OwnerUserId`) is irrelevant to this query. The optimizer chose this narrower nonclustered index over the clustered index because it already includes the needed columns (`Score`, `PostTypeId`, `CreationDate`, `Id`), but still reads all 40,700,647 rows.

**Impact**: 190.43 subtree cost. The Posts table contributes the build side of the hash join, reading all 40.7M rows.

**Note**: For this specific query, there is no efficient way to filter Posts — the query needs all posts that have matching votes. The join itself is the filter. This problem is secondary and will be partially mitigated once the Votes scan is reduced.

---

### Problem 3 — MAXDOP = 1 Prevents Parallelism (HIGH)

**Evidence**: Server configuration `max degree of parallelism = 1` on a server with **20 logical CPUs**. The plan cost is 2,250.73 (well above the cost threshold of 5), yet the engine is forced to execute on a single thread.

**Impact**: The query spends 17,372 ms of CPU time, all on one core. With parallelism, the hash join and scan operations could distribute work across multiple cores, potentially reducing elapsed time by 4–8x.

**Current setting**:
| Setting | Value |
|---|---|
| `max degree of parallelism` | 1 |
| `cost threshold for parallelism` | 5 |
| Server CPU count | 20 |

---

### Problem 4 — Low Statistics Sampling on Votes (MEDIUM)

**Evidence**: Auto-created statistics on the Votes table are sampled at only **0.47%** (703,704 rows out of 150.8M). The `PK_Votes__Id` statistic was last updated on **2025-06-10** — over 9 months ago.

| Statistic | Last Updated | Sample % | Modification Count |
|---|---|---|---|
| `PK_Votes__Id` | 2025-06-10 | 0.46% | 0 |
| `_WA_Sys_00000002` (PostId) | 2026-03-05 | 0.47% | 0 |
| `_WA_Sys_00000006` (CreationDate) | 2026-03-06 | 0.47% | 0 |

**Impact**: The optimizer estimated 9,927,060 rows from the Votes scan; actual was 10,602,588 — a 6.8% underestimate. While not catastrophic here, low sampling increases the risk of poor plan choices, especially for non-uniform distributions.

---

### No Implicit Conversions Detected

All join and filter columns have matching data types:
- `v.PostId` (int) = `p.Id` (int) — no conversion
- `v.CreationDate` (datetime) compared to string literals — implicit conversion to datetime is safe and SARGable

### No Query Rewrite Needed

The query is well-structured:
- SARGable range predicates on `CreationDate`
- No scalar UDFs, cursors, or row-by-row processing
- No `SELECT *` — only needed columns
- Proper INNER JOIN syntax
- No correlated subqueries

---

## Recommendations (Ranked by Impact)

### 1. Create Index on Votes.CreationDate (CRITICAL — estimated 30-50% improvement)

Create a nonclustered index to convert the clustered index scan to an index seek. **Script**: `Create-Indexes.sql`

```sql
CREATE NONCLUSTERED INDEX [IX_Votes_CreationDate_PostId_BountyAmount]
ON [dbo].[Votes] ([CreationDate])
INCLUDE ([PostId], [BountyAmount]);
```

**Expected improvement**: Reduces Votes reads from 150.8M rows to ~10.6M rows. Logical reads for Votes should drop from ~694,000+ pages to ~60,000-80,000 pages.

---

### 2. Change MAXDOP to Allow Parallelism (HIGH — estimated 4-8x elapsed time reduction)

With 20 logical CPUs, set MAXDOP to 4 or 5 (common best practice: CPUs / 4, rounded up).

```sql
EXEC sp_configure 'max degree of parallelism', 4;
RECONFIGURE;
```

**Script**: `Manual-Changes.md` — requires server-level configuration change.

---

### 3. Update Statistics on Votes with Higher Sampling (MEDIUM)

Update the auto-created statistics with full scan or higher sample rate. **Script**: `Update-Statistics.sql`

```sql
UPDATE STATISTICS [dbo].[Votes] WITH FULLSCAN;
```

**Expected improvement**: Better cardinality estimates, reducing risk of suboptimal plans.

---

## Diagnostic Queries Used

```sql
-- Baseline performance capture
SET STATISTICS IO ON; SET STATISTICS TIME ON;
-- (query executed) --
SET STATISTICS IO OFF; SET STATISTICS TIME OFF;

-- Execution plan from DMV
SELECT qs.*, CAST(qp.query_plan AS NVARCHAR(MAX))
FROM sys.dm_exec_query_stats qs
CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle) st
CROSS APPLY sys.dm_exec_query_plan(qs.plan_handle) qp
WHERE st.text LIKE '%Votes v%INNER JOIN%Posts p%PostTypeId%';

-- Table sizes
SELECT OBJECT_NAME(ps.object_id), SUM(ps.row_count), SUM(ps.reserved_page_count) * 8.0 / 1024
FROM sys.dm_db_partition_stats ps WHERE ps.object_id IN (OBJECT_ID('dbo.Votes'), OBJECT_ID('dbo.Posts'))
AND ps.index_id IN (0,1) GROUP BY ps.object_id;

-- Existing indexes
SELECT i.name, i.type_desc, c.name, ic.key_ordinal, ic.is_included_column
FROM sys.indexes i JOIN sys.index_columns ic ... JOIN sys.columns c ...
WHERE i.object_id = OBJECT_ID('dbo.Votes') / OBJECT_ID('dbo.Posts');

-- Statistics freshness
SELECT s.name, sp.last_updated, sp.rows, sp.rows_sampled, sp.modification_counter
FROM sys.stats s CROSS APPLY sys.dm_db_stats_properties(s.object_id, s.stats_id) sp;

-- MAXDOP configuration
SELECT name, value_in_use FROM sys.configurations
WHERE name IN ('max degree of parallelism', 'cost threshold for parallelism');

-- Missing index DMV
SELECT mid.statement, mid.inequality_columns, mid.included_columns, migs.avg_user_impact
FROM sys.dm_db_missing_index_details mid ...;
```
