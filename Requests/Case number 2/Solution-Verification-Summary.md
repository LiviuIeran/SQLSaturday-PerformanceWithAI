# Solution Verification Summary

## Case: Case number 2
## Date: 2026-03-06
## Scenario: 1 — Query Analysis

## Problem Summary

The query joins `dbo.Votes` (150.8M rows) with `dbo.Posts` (40.7M rows), filtering votes from Jan–Jun 2015. Baseline performance was 17.4 seconds elapsed time with 891,726 logical reads due to:
1. A full clustered index scan on `dbo.Votes` (no index on `CreationDate`)
2. MAXDOP = 1 forcing single-threaded execution on a 20-CPU server
3. Low statistics sampling (0.47%) on Votes

## Original Query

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

---

## Actions Taken

### 1. Update Statistics on dbo.Votes (FULLSCAN)
- **Script**: `Update-Statistics.sql`
- **Statement executed**: `UPDATE STATISTICS [dbo].[Votes] WITH FULLSCAN;`
- **Result**: Success
- **Verification**: All 5 statistics now show `rows_sampled = 150,784,380` (100% sample rate), up from 0.47%. Last updated: 2026-03-06.

### 2. Create Nonclustered Index on Votes.CreationDate
- **Script**: `Create-Indexes.sql`
- **Statement executed**:
  ```sql
  CREATE NONCLUSTERED INDEX [IX_Votes_CreationDate_PostId_BountyAmount]
  ON [dbo].[Votes] ([CreationDate])
  INCLUDE ([PostId], [BountyAmount]);
  ```
- **Result**: Success
- **Verification**: Confirmed index exists with key column `CreationDate` and included columns `PostId`, `BountyAmount`.

### 3. Change MAXDOP from 1 to 4
- **Script**: `Manual-Changes.md`
- **Statement executed**: `EXEC sp_configure 'max degree of parallelism', 4; RECONFIGURE;`
- **Result**: Success
- **Verification**: `value_in_use = 4` confirmed.

### 4. Change Cost Threshold for Parallelism from 5 to 50
- **Script**: `Manual-Changes.md`
- **Statement executed**: `EXEC sp_configure 'cost threshold for parallelism', 50; RECONFIGURE;`
- **Result**: Success
- **Verification**: `value_in_use = 50` confirmed.

### 5. Clear Plan Cache
- **Statement executed**: `DBCC FREEPROCCACHE;`
- **Result**: Success
- **Notes**: Forces new plans to be compiled using the new index and parallelism settings.

### Skipped Actions
- None. All recommended changes were within the allowed scope.

---

## Performance Comparison

### Metric Comparison Table

| Metric | Before | After | Change | % Improvement |
|---|---|---|---|---|
| **Elapsed Time (ms)** | 17,373 | 2,826 | -14,547 | **83.7%** |
| **CPU Time (ms)** | 17,372 | 10,516 | -6,856 | **39.5%** |
| **Logical Reads (pages)** | 891,726 | 234,522 | -657,204 | **73.7%** |
| **Physical Reads (pages)** | 888,309 | 196,653 | -691,656 | **77.9%** |
| **Plan Cost** | 2,250.73 | 350.12 | -1,900.61 | **84.4%** |
| **Rows Returned** | 48 | 48 | 0 | — |
| **Data Correctness** | — | Verified | — | Results identical |

### Execution Plan Changes

| Aspect | Before | After |
|---|---|---|
| **Votes access** | Clustered Index Scan (PK_Votes__Id) — 150.8M rows read | **Index Seek** (IX_Votes_CreationDate_PostId_BountyAmount) — 10.7M rows read |
| **Posts access** | Index Scan (full 40.7M rows) | Index Scan with **Bitmap filter** (rows filtered before hash join) |
| **Parallelism** | Serial (MAXDOP 1) | **Parallel DOP 4** (2 branches) |
| **Aggregation** | Hash Match (single-threaded) | **Partial + Global aggregation** with Repartition Streams |
| **Votes subtree cost** | 678.22 | **28.43** (95.8% reduction) |
| **No missing index hints** | Had missing index suggestion | **No hints** — optimizer is satisfied |
| **Statistics sampling** | 0.47% on Votes | **100%** on all statistics |

### Key Observations

1. **Index Seek on Votes**: The new `IX_Votes_CreationDate_PostId_BountyAmount` index converts the scan of 150.8M rows into a seek of only 10.7M rows — a **14:1 reduction** in rows read from the Votes table.

2. **Parallelism enabled**: With MAXDOP 4, the engine distributes work across 4 threads. CPU time (10,516 ms) is higher than elapsed time (2,826 ms), confirming effective parallel execution. The 4 threads finished in ~2.8s wall clock, versus 17.4s on a single thread.

3. **Bitmap filter optimization**: The parallel plan introduces a Bitmap operator that pre-filters Posts rows before the hash join probe, further reducing work.

4. **CPU time increased relative to elapsed**: CPU went from 17,372 ms to 10,516 ms (39.5% less total CPU), while elapsed dropped from 17,373 ms to 2,826 ms (83.7% less wall clock). This indicates the index seek also reduced total computation, and parallelism distributed the remaining work effectively.

---

## Overall Assessment

**Excellent** — All three fixes were successful. Combined impact:
- **6.1x faster** elapsed time (17.4s → 2.8s)
- **3.8x fewer** logical reads (892K → 235K pages)
- **6.4x lower** plan cost (2,251 → 350)
- Data correctness verified (identical 48 rows returned)

## Conclusion

The fixes fully addressed all identified problems:
- The Votes clustered index scan was eliminated by the new nonclustered index
- Single-threaded execution was resolved by MAXDOP 4
- Statistics accuracy was improved from 0.47% to 100% sampling

## Remaining Issues

- **Posts index scan**: The `IX_Posts_OwnerUserId_PostTypeId_CreationDate` index is still scanned for all 40.7M rows. This is inherent to the query design (all posts that have matching votes are needed). The Bitmap filter mitigates this partially. A narrower covering index on Posts could help but the improvement would be marginal compared to what was already achieved.

## Further Recommendations

1. **Monitor parallelism impact**: Watch for CXPACKET/CXCONSUMER waits over the next few days to confirm MAXDOP 4 is appropriate for the overall workload.
2. **Periodic statistics maintenance**: Schedule regular `UPDATE STATISTICS ... WITH SAMPLE 25 PERCENT` jobs for the Votes table to maintain cardinality estimate accuracy as data grows.
