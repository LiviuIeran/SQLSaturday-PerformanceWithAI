---
copilot-file: skill
agent: DatabaseAdministrator
skill: execution-plan-analysis
---

# Skill: Execution Plan Analysis

## Purpose
Interpret SQL Server execution plans (XML or textual) to identify performance bottlenecks.

## How to Capture the Actual Execution Plan

```sql
SET STATISTICS XML ON;

-- Execute the query here

SET STATISTICS XML OFF;
```

The result includes an XML execution plan as an additional result set. Parse this for operator details.

## How to Capture the Estimated Execution Plan

If you need the plan without actually running the query (useful for long-running queries):

```sql
SET SHOWPLAN_XML ON;
-- Note: The query below will NOT execute; it only produces the plan
-- Execute the query here
SET SHOWPLAN_XML OFF;
```

## Key Operators to Examine

### Scan Operators (Potential Problems)

| Operator | Meaning | Concern |
|---|---|---|
| **Table Scan** | Full heap scan | Always bad on large tables — add a clustered index |
| **Clustered Index Scan** | Full scan of clustered index | Bad when returning few rows — add a non-clustered index |
| **Index Scan** | Full scan of non-clustered index | May be acceptable for small result sets via narrow index, otherwise problematic |

### Seek Operators (Generally Good)

| Operator | Meaning |
|---|---|
| **Clustered Index Seek** | Efficient point/range lookup on clustered index |
| **Index Seek** | Efficient point/range lookup on non-clustered index |

### Join Operators

| Operator | Best For | Concern When |
|---|---|---|
| **Nested Loops** | Small outer input, indexed inner | Outer input is large (high actual executions on inner side) |
| **Hash Match** | Large unsorted inputs | Spills to tempdb (memory grant exceeded) |
| **Merge Join** | Both inputs sorted on join key | Rarely a problem; watch for sorts added to enable it |

### Problem Operators

| Operator | Why It's a Problem |
|---|---|
| **Key Lookup** | Extra IO per row to fetch columns not in the non-clustered index. Devastating at high row counts. |
| **Sort** | Can spill to tempdb. Indicates data not pre-sorted by an index. |
| **Table Spool (Eager/Lazy)** | Materializes intermediate results to tempdb. Often indicates a suboptimal plan. |
| **Filter** | Late filtering means too many rows processed upstream. |
| **Compute Scalar** | Usually harmless, but scalar UDF calls here cause row-by-row execution. |
| **Parallelism (Gather Streams)** | Normal for large queries, but excessive exchange operators add overhead. |

## What to Extract from the Plan XML

### Estimated vs. Actual Row Counts

For each operator, compare:
- `EstimateRows` (what the optimizer predicted)
- `ActualRows` (what actually happened)

A ratio > 10x in either direction signals a **cardinality estimation error** — the optimizer chose a poor plan based on wrong estimates. Causes include stale statistics, data skew, or complex predicates.

### Warnings

Look for these warning elements in the plan XML:
- `<Warnings>` — Contains specific warnings
- `NoJoinPredicate="true"` — Cartesian product (almost always a bug)
- `UnmatchedIndexes` — Parameterization prevented index usage
- Implicit conversion warnings — Data type mismatches in predicates
- `SpillToTempDb` — Sort or hash ran out of memory

### Memory Grant

Check `MemoryGrant` in the `<QueryPlan>` element:
- Requested memory vs. used memory
- Large requested grants can cause `RESOURCE_SEMAPHORE` waits
- Spills indicate the grant was too small

### Cost Percentages

Each operator has `EstimatedTotalSubtreeCost`. Use relative costs to identify the most expensive branches of the plan. Focus optimization efforts on the highest-cost operators.

## Saving Execution Plans to Disk

When performing Scenario 1 analysis, always save the captured execution plan to the case folder in two formats:

1. **`Baseline-ExecutionPlan.xml`** — The raw ShowPlanXML content (everything inside the `<ShowPlanXML>` root element, including the root element itself).
2. **`Baseline-ExecutionPlan.sqlplan`** — The exact same XML content, saved with a `.sqlplan` extension. This allows the file to be double-clicked and opened directly in SSMS or Azure Data Studio for graphical plan inspection.

### How to Extract the Plan

The plan XML can be obtained from:
- The result of `SET STATISTICS XML ON` (returns the plan as an additional result set).
- Querying the plan cache via `sys.dm_exec_query_plan`:

```sql
SELECT qp.query_plan
FROM sys.dm_exec_query_stats qs
CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle) st
CROSS APPLY sys.dm_exec_query_plan(qs.plan_handle) qp
WHERE st.objectid = OBJECT_ID('dbo.ProcedureName');
```

Save the `query_plan` column value (which is XML text) as both files. Both files contain identical content — only the extension differs.

## Common Fix Patterns

| Problem Found | Recommended Fix |
|---|---|
| Clustered Index Scan + low actual rows | Create non-clustered index on filter/join columns |
| Index Seek + Key Lookup + high rows | Add INCLUDE columns to the existing index to make it covering |
| Sort operator + spill | Create index with matching ORDER BY columns |
| Hash Match + spill | Update statistics; if estimates are correct, ensure adequate memory |
| Scan + estimated ≫ actual | Update statistics on the table |
| Scan + estimated ≪ actual | Statistics may need full scan update: `UPDATE STATISTICS ... WITH FULLSCAN` |
| Implicit conversion warning | Fix data type mismatch in the query or schema |
| Nested Loops with high outer rows | Consider query rewrite to enable Hash or Merge join |
| Parallelism on simple query | Check MAXDOP settings; may indicate missing index forcing large scan |
