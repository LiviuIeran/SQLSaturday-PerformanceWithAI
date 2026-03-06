# Server Performance Summary — Case 3

**Date**: March 6, 2026  
**Database**: StackOverflow  
**Scenario**: Server-wide performance investigation (user reports "server is slow")

---

## 1. Database Overview

| Table | Row Count | Size (MB) |
|---|---:|---:|
| Votes | 301,568,760 | 9,221 |
| Posts | 162,802,588 | 106,849 |
| Comments | 132,865,282 | 23,154 |
| Badges | 27,313,649 | 1,317 |
| Users | 26,752,521 | 1,107 |
| Users_conf | 26,752,521 | 1,018 |
| **Total** | **~713M rows** | **~143 GB** |

**Server Configuration**:
| Setting | Value |
|---|---|
| Max Server Memory | 8,192 MB |
| MAXDOP | 4 |
| Cost Threshold for Parallelism | 50 |
| Optimize for Ad Hoc Workloads | OFF |

---

## 2. Wait Statistics Analysis

| Wait Type | Total Wait (ms) | % of Total | Avg Wait (ms) | Category |
|---|---:|---:|---:|---|
| SOS_WORK_DISPATCHER | 42,067,727,070 | 97.09% | 67 | Internal/Scheduling |
| THREADPOOL | 61,466,818 | 0.14% | 25 | **CPU** |
| PAGEIOLATCH_SH | 12,365,611 | 0.03% | 0 | **IO** |
| CXCONSUMER | 13,880,188 | 0.03% | 10 | Parallelism |
| CXPACKET | 4,528,111 | 0.01% | 0 | Parallelism |
| SOS_SCHEDULER_YIELD | 1,142,420 | ~0% | 0 | **CPU** |
| IO_COMPLETION | 266,448 | ~0% | 0 | **IO** |
| WRITELOG | 24,160 | ~0% | 1 | IO/Log |

### Wait Stats Diagnosis

- **THREADPOOL (61.5 seconds total, 2.39M tasks)**: Indicates thread starvation — requests are waiting to get a worker thread. This is a sign of either excessive concurrent queries or queries running too long that consume all available threads.
- **PAGEIOLATCH_SH (12.4 seconds, 39.5M tasks)**: Extremely high task count for IO waits indicates data pages are frequently read from disk rather than cache. Given PLE = 0 and 143 GB database with only 8 GB max memory, the buffer pool is constantly churning.
- **CXPACKET + CXCONSUMER (~18.4 seconds combined)**: Parallelism waits indicate skewed parallel plans caused by table scans on large tables.
- **SOS_SCHEDULER_YIELD (1.1 seconds, signal_wait = 1.14 seconds)**: Nearly 100% signal wait — threads are ready but can't get CPU time, confirming CPU pressure.

---

## 3. Memory Pressure — **CRITICAL**

| Metric | Value | Threshold | Status |
|---|---|---|---|
| Page Life Expectancy | **0 seconds** | > 300s | **CRITICAL** |
| Max Server Memory | 8,192 MB | — | **Severely undersized** |
| Database Size | ~143 GB | — | 17x larger than memory |

**Diagnosis**: Page Life Expectancy of **0** means the buffer pool is constantly flushing pages. Every query must read from disk because there is no room to cache data. This is the **#1 root cause of server slowness**.

With a 143 GB database and only 8 GB of memory, the server can cache less than 6% of the data at any given time. Every large table scan evicts cached pages, forcing other queries to re-read from disk.

---

## 4. CPU Pressure — **MODERATE**

| Scheduler ID | Current Tasks | Runnable Tasks | Active Workers |
|---|---:|---:|---:|
| 0 | 8 | 2 | 8 |
| 1 | 9 | 1 | 8 |
| 2 | 7 | 0 | 7 |
| 3 | 8 | 0 | 8 |
| 10 | 12 | 2 | 11 |
| 11 | 12 | 3 | 11 |
| 12 | 11 | 1 | 11 |
| 13 | 10 | 0 | 10 |

**Diagnosis**: `runnable_tasks_count` of 1–3 on multiple schedulers indicates moderate CPU pressure. This is secondary — driven primarily by expensive table scans forced by missing indexes and inadequate memory.

---

## 5. Blocking — None Detected

No active blocking chains were found at the time of investigation.

---

## 6. TempDB Contention — None Detected

No PAGELATCH waits on TempDB pages (2:x:x) were observed.

---

## 7. Statistics Freshness — No Stale Statistics

No statistics with pending modifications were detected.

---

## 8. Currently Running Expensive Queries

At the time of analysis, **5 concurrent expensive queries** were running:

| Session | Command | CPU (ms) | Elapsed (s) | Reads | Wait Type | Query |
|---|---|---:|---:|---:|---|---|
| 117 | INSERT | 20,443 | 33 | 562,275 | PAGEIOLATCH_SH | VoteStats insert (Votes JOIN Posts) |
| 116 | SELECT | 15,462 | 15 | 2 | CXSYNC_PORT | Top 20 vote counts (Votes JOIN Posts) |
| 112 | SELECT | 44,675 | 14 | 0 | CXSYNC_PORT | Sum ViewCount by LastEditorDisplayName |
| 118 | SELECT | 2,182 | 2 | 2 | CXSYNC_PORT | Users by EmailHash with correlated subqueries |
| 115 | SELECT | 3,790 | 1 | 2 | CXSYNC_PORT | Top 20 vote counts (duplicate) |

These queries are all doing **full table scans** on tables with hundreds of millions of rows due to missing indexes.

---

## 9. Top Resource-Consuming Queries (from plan cache)

Ranked by total logical reads:

| # | Total Reads | Executions | Avg Reads | Avg CPU (ms) | Avg Elapsed (ms) | Query Summary |
|---|---:|---:|---:|---:|---:|---|
| 1 | 56,620,626 | 5 | 11,324,125 | 85,700 | 57,064 | Top 500 users by avg answer score (Posts + Users, filter PostTypeId=2) |
| 2 | 44,732,083 | 4 | 11,183,020 | 62,554 | 43,998 | Sum ViewCount by LastEditorDisplayName |
| 3 | 6,018,714 | 21 | 286,605 | 2,579 | 3,709 | Users by EmailHash with correlated subqueries |
| 4 | 5,551,745 | 2 | 2,775,872 | 11,337 | 5,053 | Comments count by Score for UserId |
| 5 | 4,195,906 | 6 | 699,317 | 16,402 | 9,325 | Top 20 vote counts (Votes JOIN Posts) |
| 6 | 2,904,195 | 15 | 193,613 | 6,199 | 6,670 | MAX(CreationDate) from Posts |
| 7 | 2,082,844 | 14 | 148,774 | 4,470 | 4,889 | VoteStats aggregation (Votes JOIN Posts) |
| 8 | 1,827,447 | 6 | 304,574 | 9,276 | 14,013 | User percentile ranking by Reputation |
| 9 | 1,686,793 | 1 | 1,686,793 | 18,542 | 5,686 | User activity summary with 4 correlated subqueries |
| 10 | ~1,500,000 | 3 | ~490,000 | 7,000–10,000 | ~2,000 | SELECT * FROM Votes WHERE PostId = @PostId (3 executions) |

**Pattern**: The top queries all perform full table scans on Posts (163M rows, 107 GB) and Votes (302M rows, 9 GB) because critical nonclustered indexes are missing.

---

## 10. Missing Index Recommendations (from DMVs)

| Impact Score | Table | Equality Columns | Inequality Columns | Include Columns | Seeks |
|---:|---|---|---|---|---:|
| 4,975,008 | Posts | ClosedDate, CommunityOwnedDate, PostTypeId | — | OwnerUserId, Score | 6 |
| 4,141,873 | Posts | LastEditorDisplayName | — | ViewCount | 5 |
| 2,065,994 | Votes | PostId | VoteTypeId | CreationDate | 15 |
| 1,050,768 | Votes | — | VoteTypeId | PostId, CreationDate | 15 |
| 413,875 | Comments | UserId | — | Score | 2 |
| 332,650 | Votes | VoteTypeId | — | PostId | 6 |
| 230,417 | Posts | AcceptedAnswerId | — | OwnerUserId | 7 |
| 89,947 | Posts | OwnerUserId, ParentId | — | Score | 8 |
| 81,205 | Users | — | Reputation, UpVotes | DownVotes | 8 |

---

## 11. Existing Indexes (Only PKs + 3 NCIs)

The database has **only clustered primary keys** on every table plus **3 nonclustered indexes**:

| Table | Index | Key Columns |
|---|---|---|
| Posts | IX_Posts_OwnerUserId_PostTypeId_CreationDate | OwnerUserId, PostTypeId, CreationDate |
| Comments | IX_Comments_PostId_CreationDate | PostId, CreationDate |
| Votes | IX_Votes_CreationDate_PostId_BountyAmount | CreationDate |

**This is severely under-indexed for a 143 GB database with heavy read workloads.**

---

## 12. Root Cause Diagnosis

### Primary Bottleneck: **Memory + Missing Indexes**

The root cause chain is:

1. **Missing indexes** → Queries must perform full table scans of 100M–300M row tables
2. **Full table scans** → Read massive amounts of data pages from disk (107 GB for Posts alone)
3. **Insufficient memory (8 GB for 143 GB DB)** → Pages cannot be cached, PLE = 0
4. **Disk IO saturation** → PAGEIOLATCH_SH waits with 39.5M waits
5. **Long-running queries** → Hold threads, causing THREADPOOL waits
6. **CPU pressure** → Sorting/hashing hundreds of millions of rows in parallel

---

## 13. Prioritized Recommendations

### Priority 1 — Create Missing Indexes (Highest Impact)
**Expected Impact**: 80–95% reduction in IO for top queries  
**File**: `Create-Indexes.sql`

The top 5 missing indexes alone would eliminate billions of logical reads. The Votes table (302M rows) has no functional nonclustered index on `PostId` or `VoteTypeId`, forcing a full scan on every join to Posts.

### Priority 2 — Increase Max Server Memory
**Expected Impact**: Dramatic improvement in PLE and page cache hit ratio  
**File**: `Manual-Changes.md`

8 GB is impossibly small for a 143 GB database. Increasing to at least 32–64 GB (if hardware allows) would enable meaningful caching of hot pages and reduce PAGEIOLATCH waits by orders of magnitude.

### Priority 3 — Enable "Optimize for Ad Hoc Workloads"
**Expected Impact**: Reduces plan cache bloat from single-use ad hoc queries  
**File**: `Manual-Changes.md`

### Priority 4 — Update Statistics
**Expected Impact**: Ensures optimizer has accurate cardinality estimates after index creation  
**File**: `Update-Statistics.sql`

### Priority 5 — Review and Rewrite Top Queries
- The #1 query (Top 500 users by answer score) averages 11.3M reads and 57 seconds per execution
- The correlated subquery pattern in the User Activity query (#9) is highly inefficient
- `SELECT * FROM Votes WHERE PostId = @PostId` returns all columns — add column projections

---

## Files Created

| File | Description |
|---|---|
| `Server-Performance-Summary.md` | This report |
| `Create-Indexes.sql` | Index creation scripts with IF NOT EXISTS guards |
| `Update-Statistics.sql` | Statistics update scripts for tables after indexing |
| `Manual-Changes.md` | Server configuration recommendations |
