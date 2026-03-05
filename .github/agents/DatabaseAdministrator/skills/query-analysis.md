---
copilot-file: skill
agent: DatabaseAdministrator
skill: query-analysis
---

# Skill: Query Analysis

## Purpose
Analyze individual SQL queries and stored procedures for performance problems.

## Techniques

### 1. Capture Baseline Performance

Run the query with statistics enabled to measure actual performance:

```sql
SET STATISTICS IO ON;
SET STATISTICS TIME ON;

-- Execute the query or stored procedure here

SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
```

Record from the output:
- **CPU time** (ms)
- **Elapsed time** (ms)
- **Logical reads** per table (pages read from buffer cache)
- **Physical reads** per table (pages read from disk)
- **Read-ahead reads** per table (pages pre-fetched from disk)
- **LOB logical/physical reads** if applicable

### 2. Capture Execution Plan

Use `SET STATISTICS XML ON` to get the actual (post-execution) plan:

```sql
SET STATISTICS XML ON;

-- Execute the query or stored procedure here

SET STATISTICS XML OFF;
```

From the XML plan, extract:
- Operator types (Scan, Seek, Lookup, Hash Match, Sort, etc.)
- Estimated vs. actual row counts per operator
- Estimated vs. actual executions per operator
- Cost percentages
- Warnings (implicit conversions, missing indexes, spills)
- Memory grants (requested vs. used)

### 3. For Stored Procedures

When analyzing a stored procedure:

```sql
-- First, get the procedure definition
SELECT OBJECT_DEFINITION(OBJECT_ID('dbo.ProcedureName'));
```

```sql
-- Check if it exists in the plan cache with multiple plans (parameter sniffing)
SELECT 
    qs.plan_handle,
    qs.execution_count,
    qs.total_worker_time / qs.execution_count AS avg_cpu_time,
    qs.total_logical_reads / qs.execution_count AS avg_logical_reads,
    qs.total_elapsed_time / qs.execution_count AS avg_elapsed_time
FROM sys.dm_exec_query_stats qs
CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle) st
WHERE st.objectid = OBJECT_ID('dbo.ProcedureName')
ORDER BY qs.total_worker_time DESC;
```

Then execute the procedure with statistics and plan capture enabled.

### 4. Identify Problem Patterns

Look for these common issues:

| Pattern | Indicator | Typical Fix |
|---|---|---|
| **Table Scan** | Scan operator on large table, high logical reads | Add appropriate index |
| **Key Lookup** | Key Lookup with high actual rows | Add INCLUDE columns to existing index |
| **Implicit Conversion** | Warning in plan XML | Fix data type mismatch in predicate |
| **Sort Spill** | Sort operator with spill warnings | Add index that provides pre-sorted data, or increase memory grant |
| **Hash Spill** | Hash Match with spill warnings | Improve cardinality estimates, update statistics |
| **Cardinality Error** | Estimated rows ≪ or ≫ actual rows | Update statistics, use query hints, rewrite query |
| **Parameter Sniffing** | Multiple plans with varying performance | Use OPTIMIZE FOR, RECOMPILE, or plan guides |
| **Unnecessary Columns** | SELECT * or unused columns in output | Select only needed columns |
| **Missing WHERE clause** | Full table processing | Add appropriate filtering |
| **Scalar UDF** | Scalar function in SELECT or WHERE | Rewrite as inline TVF or JOIN |
| **Row-by-row (RBAR)** | Cursor or WHILE loop | Rewrite as set-based operation |

### 5. Quantify Impact

For every issue found, quantify:
- How many logical reads does this cause?
- How many rows are processed unnecessarily?
- What percentage of total query cost does this represent?
- What is the estimated improvement from the recommended fix?
