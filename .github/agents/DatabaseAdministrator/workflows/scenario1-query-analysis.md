---
copilot-file: workflow
agent: DatabaseAdministrator
workflow: scenario1-query-analysis
---

# Workflow: Scenario 1 — Query / Stored Procedure Analysis

## Trigger
The user provides one or more SQL queries or stored procedure names/calls to analyze for performance.

## Prerequisites
- Access to the MCP StackOverflow database via `mcp_stackoverflow_execute_sql`
- The query or stored procedure call to analyze

## Steps

### Step 1: Set Up the Case Folder

1. List the `Requests/` directory to find existing `Case number X` folders.
2. Determine the next sequential case number.
3. Create the new folder: `Requests/Case number {X}/`

### Step 2: Retrieve Stored Procedure Definitions (if applicable)

If the user provided a stored procedure name:

```sql
SELECT OBJECT_DEFINITION(OBJECT_ID('dbo.ProcedureName'));
```

Save the definition for analysis. Understand the full logic before executing.

### Step 3: Capture Baseline Performance

For each query/procedure:

```sql
SET STATISTICS IO ON;
SET STATISTICS TIME ON;

-- Execute the query or EXEC the stored procedure with provided parameters

SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
```

Record:
- CPU time (ms)
- Elapsed time (ms)
- Per-table: logical reads, physical reads, read-ahead reads
- Row counts returned

### Step 4: Capture the Execution Plan

```sql
SET STATISTICS XML ON;

-- Execute the query or stored procedure again

SET STATISTICS XML OFF;
```

Analyze the execution plan following `skills/execution-plan-analysis.md`.

**Save the plan to disk**: Extract the XML execution plan from the query results and save it to the case folder:
- **`Baseline-ExecutionPlan.sqlplan`** — The XML content saved with a `.sqlplan` extension so it can be opened directly in SSMS or Azure Data Studio for visual inspection.

Alternatively, retrieve the plan from `sys.dm_exec_query_plan` if needed:

```sql
SELECT qp.query_plan
FROM sys.dm_exec_query_stats qs
CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle) st
CROSS APPLY sys.dm_exec_query_plan(qs.plan_handle) qp
WHERE st.objectid = OBJECT_ID('dbo.ProcedureName');
```

### Step 5: Identify Tables Involved

From the query text and execution plan, list all tables. For each table, record:
- Table name
- Logical reads from that table
- Estimated rows vs. actual rows
- How the table was accessed (scan vs. seek)
- Join type used

### Step 6: Check Existing Indexes

For every table identified in Step 5, query existing indexes following `skills/index-analysis.md`.

### Step 7: Check for Duplicate/Overlapping Indexes

Run duplicate and overlap detection queries from `skills/index-analysis.md`.

### Step 8: Analyze and Identify Problems

Using `skills/query-analysis.md` and `skills/execution-plan-analysis.md`, identify:
- Table scans on large tables
- Key lookups with high row counts
- Implicit conversions
- Sort/hash spills
- Cardinality estimation errors
- Parameter sniffing issues
- Unnecessary columns or missing filters
- Stale statistics

### Step 9: Evaluate Query Rewrite Opportunities

Explicitly assess whether the query or stored procedure can be rewritten for better performance. Using the problems identified in Step 8 and the patterns from `skills/query-analysis.md`, check for:

- **Scalar UDFs** in SELECT or WHERE clauses → rewrite as inline table-valued functions or JOINs
- **Row-by-row processing** (cursors, WHILE loops) → rewrite as set-based operations
- **Unnecessary columns** (`SELECT *` or unused columns) → select only needed columns
- **Missing or inefficient filters** → add or improve WHERE clause predicates
- **Correlated subqueries** that execute per-row → rewrite as JOINs or use CROSS APPLY / OUTER APPLY
- **Redundant joins** or unnecessary table references → simplify the query
- **OR conditions** that prevent index usage → rewrite using UNION ALL
- **Implicit conversions** on join/filter columns → fix data type mismatches in the query
- **Functions on indexed columns** in WHERE/JOIN clauses → rewrite to be SARGable
- **Excessive use of DISTINCT or GROUP BY** that masks underlying join issues

For each rewrite opportunity found:
1. Explain **why** the current pattern is problematic (with evidence from baseline metrics)
2. Provide the **rewritten version** of the query or procedure
3. Estimate the **expected improvement**

If any rewrite opportunities are identified, a `Rewritten-Queries.sql` file **must** be generated in Step 12.

### Step 10: Check Statistics Freshness

For tables with suspected cardinality issues:

```sql
SELECT 
    s.name AS stat_name,
    sp.last_updated,
    sp.rows,
    sp.rows_sampled,
    sp.modification_counter
FROM sys.stats s
CROSS APPLY sys.dm_db_stats_properties(s.object_id, s.stats_id) sp
WHERE s.object_id = OBJECT_ID('dbo.TableName');
```

### Step 11: Formulate Recommendations

For each problem found (including query rewrite opportunities from Step 9), create a specific, actionable recommendation:
1. Describe the problem with supporting evidence
2. Quantify the impact (reads, rows, time)
3. Propose the solution (index change, statistics update, **or query rewrite**)
4. Estimate the expected improvement
5. Rank by expected impact (highest first)

### Step 12: Generate Output Files

Create the following files in the case folder:

#### Always Created:
- **`Analysis-Summary.md`**: Complete report with:
  - Query/procedure analyzed (text)
  - Baseline performance (timing, IO)
  - Tables involved with per-table statistics
  - Problems identified with evidence
  - Recommendations ranked by impact
  - Expected outcomes

- **`Baseline-ExecutionPlan.sqlplan`**: The execution plan saved with `.sqlplan` extension for direct visual inspection in SSMS or Azure Data Studio.

#### Created Only If Applicable:
- **`Rewritten-Queries.sql`**: If any query needs structural changes. Include:
  - Original query as a comment
  - Rewritten query with explanation comments
  - Both should be executable

- **`Create-Indexes.sql`**: If new indexes are recommended. Include:
  - IF NOT EXISTS guards
  - Purpose comments per index
  - ONLINE = ON option
  - Verification queries to confirm creation

- **`Drop-Indexes.sql`**: If duplicate/unused indexes are found. Include:
  - IF EXISTS guards
  - Comment explaining why each index should be dropped
  - Impact assessment

- **`Update-Statistics.sql`**: If stale statistics are detected. Include:
  - Specific table and statistics names
  - WITH FULLSCAN where appropriate
  - Pre/post verification queries

- **`Additional-Fixes.sql`**: For any other fixes (query hints, plan guides, etc.)

### Step 13: Present Summary

After all files are created, present a concise summary to the user:
- Case folder location
- Key findings (top 3 issues)
- Files created and their purposes
- Recommended execution order for the fix scripts
