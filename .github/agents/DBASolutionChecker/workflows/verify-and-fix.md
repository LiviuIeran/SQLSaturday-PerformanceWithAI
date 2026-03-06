---
copilot-file: workflow
agent: DBASolutionChecker
workflow: verify-and-fix
---

# Workflow: Verify and Fix

## Trigger
The user points this agent to a specific `Requests/Case number X/` folder produced by the DatabaseAdministrator agent.

## Prerequisites
- Access to the MCP StackOverflow database via `mcp_stackoverflow_execute_sql`
- A completed Case folder with analysis files and fix scripts

## Steps

### Step 1: Read and Understand the Case

1. List all files in the specified `Requests/Case number X/` folder.
2. Read files in priority order:
   - `Analysis-Summary.md` or `Server-Performance-Summary.md` — Understand the problem
   - All `.sql` files — Understand the proposed fixes
   - `Manual-Changes.md` — Note manual steps
3. Extract baseline metrics:
   - For Scenario 1: execution time, logical reads, physical reads, per-table breakdown
   - For Scenario 2: relevant wait stats, PLE, top query metrics, etc.
4. Identify the original query or stored procedure call to re-run for comparison.

### Step 2: Capture Pre-Fix State (Verification Baseline)

Even though the Analysis-Summary has baseline numbers, capture a fresh baseline just before applying fixes. This accounts for any changes since the original analysis.

For Scenario 1:
```sql
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
-- Original query/procedure
SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
```

For Scenario 2:
Run the relevant diagnostic queries based on the identified problem type.

### Step 3: Execute Fix Scripts

Follow the execution order from `skills/solution-execution.md`:

#### 3a. Update Statistics (if `Update-Statistics.sql` exists)

1. Read the script.
2. Validate all statements are UPDATE STATISTICS (allowed).
3. Execute each statement.
4. Verify with `sys.dm_db_stats_properties`.

#### 3b. Create Indexes (if `Create-Indexes.sql` exists)

1. Read the script.
2. Validate all statements are CREATE INDEX with IF NOT EXISTS (allowed).
3. For each index:
   a. Pre-check: verify it doesn't already exist.
   b. Execute the CREATE INDEX.
   c. Post-check: verify it was created.

#### 3c. Server Configuration (if `Additional-Fixes.sql` or `Manual-Changes.md` has sp_configure changes)

1. Read the recommended settings.
2. Validate they are sp_configure changes (allowed).
3. Capture current settings.
4. Apply changes with RECONFIGURE.
5. Verify new settings.

#### 3d. Stored Procedure Alterations (if `Rewritten-Queries.sql` has ALTER PROCEDURE)

1. Read the rewritten procedure.
2. Capture the current procedure definition (for documentation).
3. Execute the ALTER PROCEDURE.
4. Verify the procedure was updated.

#### 3e. Clear Plan Cache for Affected Objects

```sql
-- For each stored procedure that was analyzed or altered
EXEC sp_recompile 'dbo.ProcedureName';
```

#### 3f. Note Skipped Actions

- If `Drop-Indexes.sql` exists: note that drops were recommended but not executed.
- If `Manual-Changes.md` has steps outside allowed scope: note which steps were skipped.

### Step 4: Capture Post-Fix Metrics

For Scenario 1:
```sql
-- Run 3 times, use median of runs 2 and 3
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
-- Original query/procedure
SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
```

Also capture the new execution plan:
```sql
SET STATISTICS XML ON;
-- Original query/procedure
SET STATISTICS XML OFF;
```

**Save the post-fix execution plan**: For Scenario 1 cases, extract the XML execution plan from the results (or from `sys.dm_exec_query_plan`) and save it as **`Improved-ExecutionPlan.sqlplan`** in the Case folder. This enables side-by-side graphical comparison with `Baseline-ExecutionPlan.sqlplan` in SSMS or Azure Data Studio.

For Scenario 2:
Re-run the same diagnostic queries used in the original analysis.

### Step 5: Compare Results

Follow `skills/result-comparison.md` to build the comparison:

1. Create metric comparison tables (before vs. after).
2. Calculate absolute and percentage changes.
3. Note execution plan changes.
4. Assess the improvement level (Excellent/Good/Moderate/Minimal/No Change/Regression).

### Step 6: Generate Solution-Verification-Summary.md

Create `Solution-Verification-Summary.md` in the Case folder.

For **Scenario 1** cases, also create **`Improved-ExecutionPlan.sqlplan`** containing the post-fix execution plan XML (identical content to what was analyzed, saved with `.sqlplan` extension for SSMS/Azure Data Studio).

Use this template for the summary:

```markdown
# Solution Verification Summary

## Case: Case number X
## Date: [Current date]
## Scenario: [1 - Query Analysis / 2 - Server Performance]

## Problem Summary
[From the original analysis]

## Original Query/Procedure
[The exact SQL that was analyzed]

## Actions Taken

### 1. [Action]
- Script: [filename.sql]
- Statement: [SQL executed]
- Result: Success / Failed
- Verification: [Confirmed created/updated]

[Repeat for each action]

### Skipped Actions
- [List any actions not executed due to safety constraints]

## Performance Comparison

### Before (Baseline from Analysis)
[Metrics from Analysis-Summary.md]

### After (Post-Fix Measurement)
[Freshly measured metrics]

### Comparison Table
| Metric | Before | After | Change | % Improvement |
|---|---|---|---|---|

### Per-Table Detail (Scenario 1)
| Table | Before Reads | After Reads | Change |
|---|---|---|---|

### Execution Plan Changes
[Key differences in the execution plan]

## Overall Assessment
[Excellent / Good / Moderate / Minimal / No Change / Regression]

## Conclusion
[Did the fix solve the problem? Summary of improvements.]

## Remaining Issues
[Any problems that persist]

## Further Recommendations
[Next steps if needed]
```

### Step 7: Report to User

Present a concise summary:
- What was executed
- Key metric improvements (top-line numbers)
- Overall assessment
- Any items that need human attention (skipped drops, manual steps)
