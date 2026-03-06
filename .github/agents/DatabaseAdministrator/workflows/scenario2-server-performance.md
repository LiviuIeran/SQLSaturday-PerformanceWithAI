---
copilot-file: workflow
agent: DatabaseAdministrator
workflow: scenario2-server-performance
---

# Workflow: Scenario 2 — Server Performance Investigation

## Trigger
The user reports that the server is performing slowly, without specifying particular queries.

## Prerequisites
- Access to the MCP StackOverflow database via `mcp_stackoverflow_execute_sql`

## Steps

### Step 1: Set Up the Case Folder

1. List the `Requests/` directory to find existing `Case number X` folders.
2. Determine the next sequential case number.
3. Create the new folder: `Requests/Case number {X}/`

### Step 2: Capture Wait Statistics

Run the wait statistics query from `skills/server-performance-analysis.md` Section 1.

Categorize the top waits:
- **CPU-bound**: SOS_SCHEDULER_YIELD, THREADPOOL, high signal waits
- **IO-bound**: PAGEIOLATCH_*, WRITELOG, IO_COMPLETION
- **Memory-bound**: RESOURCE_SEMAPHORE, CMEMTHREAD
- **Lock-bound**: LCK_M_*
- **Network**: ASYNC_NETWORK_IO
- **TempDB**: PAGELATCH_* on 2:x:x pages

### Step 3: Identify Top Resource-Consuming Queries

Run the top queries by reads, CPU, and duration from `skills/server-performance-analysis.md` Section 2.

Record the top 10-20 queries for potential individual analysis.

### Step 4: Check Missing Index Recommendations

Run the missing index DMV query from `skills/server-performance-analysis.md` Section 3.

Cross-reference with wait stats: if waits are IO-related, missing indexes are likely a primary cause.

### Step 5: Check Index Usage

Run the index usage query from `skills/server-performance-analysis.md` Section 4.

Identify:
- Indexes with zero seeks, scans, and lookups but high updates (unused)
- Indexes with very low usage relative to their maintenance cost

### Step 6: Check for Blocking

Run the blocking detection query from `skills/server-performance-analysis.md` Section 5.

If blocking is found:
- Identify the head blocker
- Capture the blocking and blocked queries
- Determine if it's a long-running transaction or missing index issue

### Step 7: Check Memory Pressure

Run memory pressure queries from `skills/server-performance-analysis.md` Section 6.

Evaluate:
- Page Life Expectancy: < 300 seconds on a server with < 4GB buffer pool, or proportionally for larger pools
- Memory Grants Pending: > 0 indicates memory pressure

### Step 8: Check CPU Pressure

Run CPU pressure queries from `skills/server-performance-analysis.md` Section 7.

Evaluate:
- Runnable tasks count consistently > 1 per scheduler indicates CPU pressure

### Step 9: Check TempDB Contention

Run TempDB contention query from `skills/server-performance-analysis.md` Section 8.

If contention exists, recommend:
- Additional tempdb data files (if fewer than CPU count, up to 8)
- Trace flag 1118 (for pre-2016 SQL Server)

### Step 10: Check Statistics Freshness

Run statistics freshness query from `skills/server-performance-analysis.md` Section 9.

Flag any statistics with > 20% modification counter as stale.

### Step 11: Check Currently Running Queries (if applicable)

Run the currently running queries query from `skills/server-performance-analysis.md` Section 10.

### Step 12: Diagnose Root Cause

Based on all collected data, determine the primary bottleneck:

| If Primary Wait Is | And You Also See | Root Cause Is Likely |
|---|---|---|
| PAGEIOLATCH_* | Missing indexes, table scans | Missing indexes causing excessive IO |
| PAGEIOLATCH_* | Low PLE, high physical reads | Insufficient memory / buffer pool |
| LCK_M_* | Blocking chains | Long transactions or escalation |
| SOS_SCHEDULER_YIELD | High CPU queries | Expensive queries or missing indexes |
| RESOURCE_SEMAPHORE | Large memory grants | Sub-optimal query plans |
| PAGELATCH_* (2:x:x) | Many concurrent small txns | TempDB contention |
| WRITELOG | High transaction rate | Log disk bottleneck |

### Step 13: Apply Scenario 1 to Problem Queries

If specific queries are identified as causing problems in Steps 3 or 6:
- Apply the **full Scenario 1 workflow** to each problematic query
- Create separate analysis entries within the same case folder
- Name files with query identifiers: `Query1-Analysis-Summary.md`, `Query2-Create-Indexes.sql`, etc.

### Step 14: Generate Output Files

Create in the case folder:

#### Always Created:
- **`Server-Performance-Summary.md`**: Complete server health report with:
  - Wait statistics analysis and categorization
  - Top resource-consuming queries identified
  - Missing indexes with impact scores
  - Unused indexes consuming write resources
  - Blocking analysis
  - Memory, CPU, TempDB assessment
  - Statistics freshness report
  - Root cause diagnosis
  - Prioritized recommendations

#### Created If Code Changes Are Needed:
- **`Create-Indexes.sql`**: Missing indexes with IF NOT EXISTS guards
- **`Drop-Indexes.sql`**: Unused/duplicate indexes with IF EXISTS guards
- **`Update-Statistics.sql`**: Stale statistics update scripts
- **`Additional-Fixes.sql`**: Server configuration changes, tempdb adjustments, etc.

#### Created If Manual Steps Are Needed:
- **`Manual-Changes.md`**: Step-by-step instructions for:
  - Server configuration changes (max memory, MAXDOP, cost threshold)
  - OS-level changes (disk configuration, power plan)
  - TempDB file additions/moves
  - Any change requiring a service restart

#### Created If Problem Queries Are Found:
- Per-query files following Scenario 1 naming convention

### Step 15: Present Summary

Summarize findings:
- Primary bottleneck identified
- Root cause explanation
- Top 3-5 recommendations with expected impact
- Files created and recommended execution order
