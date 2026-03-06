---
copilot-file: skill
agent: DBASolutionChecker
skill: result-comparison
---

# Skill: Result Comparison

## Purpose
Measure performance after applying fixes and compare with baseline metrics from the original analysis.

## Scenario 1 — Query Performance Comparison

### Step 1: Extract Baseline Metrics from Analysis File

Read `Analysis-Summary.md` and extract:
- Original CPU time (ms)
- Original elapsed time (ms)
- Per-table logical reads
- Per-table physical reads
- Total logical reads
- Total physical reads
- Row counts returned

### Step 2: Re-Run the Original Query

Execute the exact same query or stored procedure call with statistics:

```sql
SET STATISTICS IO ON;
SET STATISTICS TIME ON;

-- Exact same query or EXEC as the original analysis

SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
```

### Step 3: Capture Post-Fix Execution Plan

```sql
SET STATISTICS XML ON;

-- Exact same query or EXEC

SET STATISTICS XML OFF;
```

**Save the post-fix plan**: Extract the execution plan XML and save it as **`Improved-ExecutionPlan.sqlplan`** in the Case folder. This `.sqlplan` file can be opened in SSMS or Azure Data Studio for graphical comparison with `Baseline-ExecutionPlan.sqlplan`.

### Step 4: Compare Metrics

Build a comparison table:

| Metric | Before | After | Absolute Change | % Change |
|---|---|---|---|---|
| CPU Time (ms) | | | | |
| Elapsed Time (ms) | | | | |
| Total Logical Reads | | | | |
| Total Physical Reads | | | | |
| [Table1] Logical Reads | | | | |
| [Table2] Logical Reads | | | | |

Calculate percentage change as: `((After - Before) / Before) * 100`

Negative percentage = improvement (fewer reads/less time).

### Step 5: Compare Execution Plans

Note key differences:
- Scan operators replaced by Seek operators
- Key Lookups eliminated
- Sort/Hash spills resolved
- Cardinality estimates improved
- Different join types selected
- Parallelism changes

### Step 6: Evaluate Success

| Improvement Level | Criteria | Verdict |
|---|---|---|
| **Excellent** | > 90% reduction in reads or time | Problem fully resolved |
| **Good** | 50-90% reduction | Significant improvement, may need further tuning |
| **Moderate** | 20-50% reduction | Partial improvement, likely more issues remain |
| **Minimal** | < 20% reduction | Fix was not the primary bottleneck |
| **No Change** | ~0% change | Fix did not address the actual problem |
| **Regression** | Metrics increased | Fix made things worse — investigate immediately |

## Scenario 2 — Server Performance Comparison

### Determine Key Metrics Based on Problem Type

Read `Server-Performance-Summary.md` to identify the original problem category and extract the baseline values.

#### For IO-Bound Problems
Re-run:
```sql
-- Wait stats (same query as original)
SELECT TOP 10 wait_type, wait_time_ms, waiting_tasks_count
FROM sys.dm_os_wait_stats
WHERE wait_type LIKE 'PAGEIOLATCH%'
ORDER BY wait_time_ms DESC;
```

Compare: total PAGEIOLATCH wait time and per-query logical/physical reads.

#### For CPU-Bound Problems
Re-run:
```sql
-- Scheduler pressure
SELECT scheduler_id, runnable_tasks_count
FROM sys.dm_os_schedulers
WHERE scheduler_id < 255 AND status = 'VISIBLE ONLINE';
```

Compare: runnable_tasks_count and CPU time of top queries.

#### For Memory-Bound Problems
Re-run:
```sql
-- PLE
SELECT cntr_value AS PLE
FROM sys.dm_os_performance_counters
WHERE counter_name = 'Page life expectancy'
AND object_name LIKE '%Buffer Manager%';
```

Compare: PLE value and memory grants pending.

#### For Blocking Problems
Re-run blocking detection query. Compare: number of blocked sessions, wait times.

#### For Statistics-Related Problems
Compare: estimated vs. actual row counts in execution plans for affected queries.

### Important Notes on Server-Level Metrics

- **Wait stats are cumulative** since the last server restart or stats reset. For a meaningful comparison:
  - Note the exact values before applying fixes.
  - Apply fixes.
  - Wait a representative period (or run a workload).
  - Re-check values and calculate the delta during the test period.
  
- If the server was recently restarted, wait stats may not be meaningful yet. Focus on per-query metrics in that case.

- For instantaneous metrics (PLE, runnable_tasks_count, blocking), take multiple samples over a few seconds and use the average.

## Result Documentation Format

Always produce a structured comparison in the `Solution-Verification-Summary.md`:

```markdown
## Performance Comparison

### Query: [Query or Procedure Name]

| Metric | Before | After | Change | Verdict |
|---|---|---|---|---|
| CPU Time | Xms | Yms | -Z% | ✓ Improved |
| Elapsed Time | Xms | Yms | -Z% | ✓ Improved |
| Logical Reads | X | Y | -Z% | ✓ Improved |
| Physical Reads | X | Y | -Z% | ✓ Improved |

### Execution Plan Changes
- [Table1]: Clustered Index Scan → Index Seek (new index IX_...)
- Key Lookup on [Table2] eliminated (INCLUDE columns added)

### Overall Assessment: [Excellent/Good/Moderate/Minimal/No Change/Regression]
```

## Multiple Runs for Accuracy

When possible, run the query 3 times and use the median values to account for:
- Cold vs. warm cache effects
- Background activity variance
- Plan compilation overhead on first run

For the first run, clear the plan cache for the object:
```sql
EXEC sp_recompile 'dbo.ObjectName';
```

Then run 3 times and take the median of runs 2 and 3 (first run includes compilation).
