---
copilot-file: skill
agent: DBASolutionChecker
skill: solution-execution
---

# Skill: Solution Execution

## Purpose
Execute fix scripts from the Case folder against the MCP StackOverflow database in a controlled, verified manner.

## Execution Principles

1. **Read before executing**: Always read the full script and understand every statement before running it.
2. **One change at a time**: Execute changes individually or in small logical groups so improvements can be attributed.
3. **Verify after each change**: Confirm the change took effect (e.g., index exists after CREATE INDEX).
4. **Handle errors gracefully**: If a statement fails, log the error and continue with the next change.

## Executing Index Creation Scripts

### Pre-Check
Before running a CREATE INDEX from the script:

```sql
-- Verify the index does not already exist
SELECT name, type_desc 
FROM sys.indexes 
WHERE object_id = OBJECT_ID('dbo.TableName') 
AND name = 'IX_IndexName';
```

### Execute
Run the CREATE INDEX statement from the script. The script should include IF NOT EXISTS guards, but double-check.

### Post-Check
```sql
-- Verify the index was created successfully
SELECT 
    i.name AS index_name,
    i.type_desc,
    STRING_AGG(
        CASE WHEN ic.is_included_column = 0 
             THEN c.name ELSE NULL END, ', '
    ) WITHIN GROUP (ORDER BY ic.key_ordinal) AS key_columns,
    STRING_AGG(
        CASE WHEN ic.is_included_column = 1 
             THEN c.name ELSE NULL END, ', '
    ) WITHIN GROUP (ORDER BY ic.index_column_id) AS included_columns
FROM sys.indexes i
JOIN sys.index_columns ic ON i.object_id = ic.object_id AND i.index_id = ic.index_id
JOIN sys.columns c ON ic.object_id = c.object_id AND ic.column_id = c.column_id
WHERE i.object_id = OBJECT_ID('dbo.TableName')
AND i.name = 'IX_IndexName'
GROUP BY i.name, i.type_desc;
```

## Executing Statistics Updates

### Execute
Run the UPDATE STATISTICS statement from the script.

### Post-Check
```sql
-- Verify statistics were updated
SELECT 
    s.name AS stat_name,
    sp.last_updated,
    sp.rows,
    sp.rows_sampled,
    sp.modification_counter
FROM sys.stats s
CROSS APPLY sys.dm_db_stats_properties(s.object_id, s.stats_id) sp
WHERE s.object_id = OBJECT_ID('dbo.TableName')
AND s.name = 'StatName';
```

## Executing Stored Procedure Alterations

When a `Rewritten-Queries.sql` contains a rewritten stored procedure:

1. Get the current procedure definition first (for rollback documentation):
```sql
SELECT OBJECT_DEFINITION(OBJECT_ID('dbo.ProcedureName'));
```

2. Execute the ALTER PROCEDURE statement from the script.

3. Verify:
```sql
-- Check the procedure was altered
SELECT modify_date 
FROM sys.objects 
WHERE object_id = OBJECT_ID('dbo.ProcedureName');
```

## Executing Server Configuration Changes

Only execute `sp_configure` changes that are within scope:

```sql
-- Check current value first
EXEC sp_configure 'setting_name';
```

```sql
-- Apply the change
EXEC sp_configure 'setting_name', new_value;
RECONFIGURE;
```

```sql
-- Verify
EXEC sp_configure 'setting_name';
```

## Clearing Plan Cache After Changes

After all changes are applied, clear the plan cache for affected objects:

```sql
-- For specific stored procedures
EXEC sp_recompile 'dbo.ProcedureName';
```

```sql
-- If many objects were affected, use targeted approach
-- Clear plan for a specific database (less disruptive than full cache clear)
-- Only use DBCC FREEPROCCACHE if absolutely necessary
DECLARE @dbid INT = DB_ID();
DBCC FLUSHPROCINDB(@dbid);
```

## Error Handling

If any statement fails:
1. Record the exact error message and error number.
2. Record which statement failed.
3. Determine if it's safe to continue with remaining statements.
4. If the failure is due to permissions, note it and continue.
5. If the failure could leave the database in an inconsistent state, STOP.
6. Include all errors in the Solution-Verification-Summary.md.

## Execution Log Format

For each statement executed, record:

```
[TIMESTAMP] EXECUTING: <statement summary>
[TIMESTAMP] RESULT: Success | Failed (Error: <message>)
[TIMESTAMP] VERIFICATION: <verification result>
```
