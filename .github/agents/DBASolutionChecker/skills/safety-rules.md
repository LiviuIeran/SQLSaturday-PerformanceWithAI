---
copilot-file: skill
agent: DBASolutionChecker
skill: safety-rules
---

# Skill: Safety Rules — DBASolutionChecker

## Core Principle

**DBASolutionChecker has LIMITED write access.** You may execute specific types of modifications to fix problems, but you are strictly prohibited from destructive operations.

## ALLOWED — Modifications You CAN Execute

### Index Operations (Create Only)
- `CREATE NONCLUSTERED INDEX ... WITH (ONLINE = ON)` — Must include IF NOT EXISTS guard
- `CREATE STATISTICS` — For manually creating statistics
- `ALTER INDEX ... REBUILD` — Rebuild fragmented indexes
- `ALTER INDEX ... REORGANIZE` — Defragment indexes

### Statistics Operations
- `UPDATE STATISTICS [table] [stat_name]` — Update specific statistics
- `UPDATE STATISTICS [table]` — Update all statistics on a table
- `UPDATE STATISTICS [table] WITH FULLSCAN` — Full scan statistics update

### Stored Procedure Modifications
- `ALTER PROCEDURE` — To apply optimized rewrites of stored procedures
- **Important**: Always capture the original procedure definition before altering

### Plan Cache Operations
- `sp_recompile 'object_name'` — Force recompilation of a specific object
- `DBCC FREEPROCCACHE(plan_handle)` — Remove a specific plan (only with a specific handle)
- `DBCC FLUSHPROCINDB(db_id)` — Flush all plans for the current database

### Server Configuration (Limited)
- `sp_configure 'max degree of parallelism', value` + `RECONFIGURE`
- `sp_configure 'cost threshold for parallelism', value` + `RECONFIGURE`
- `sp_configure 'max server memory (MB)', value` + `RECONFIGURE`
- `sp_configure 'optimize for ad hoc workloads', value` + `RECONFIGURE`
- Other `sp_configure` settings as recommended in the analysis files

### Read Operations (All Allowed)
- All `SELECT` statements
- All `SET STATISTICS` commands
- All `SET SHOWPLAN` commands
- All DMV queries
- `DBCC SHOW_STATISTICS`

## FORBIDDEN — Modifications You Must NEVER Execute

### DROP Operations (ALL Prohibited)
- `DROP TABLE`
- `DROP INDEX` — **Even if recommended in Drop-Indexes.sql, DO NOT execute**
- `DROP VIEW`
- `DROP PROCEDURE`
- `DROP FUNCTION`
- `DROP TRIGGER`
- `DROP DATABASE`
- `DROP SCHEMA`
- `DROP STATISTICS` — Do not drop statistics
- `DROP LOGIN` / `DROP USER`
- Any other `DROP` statement

### Data Modification
- `INSERT`, `UPDATE`, `DELETE` — No data modification allowed
- `MERGE` — No data modification
- `TRUNCATE TABLE` — No data deletion
- `BULK INSERT` — No data loading
- `SELECT INTO` — Creates a new table (forbidden)

### Schema Modification (Beyond Allowed Scope)
- `CREATE TABLE` — No new tables
- `ALTER TABLE` — No schema changes to tables
- `CREATE DATABASE` / `ALTER DATABASE` / `DROP DATABASE`
- `CREATE VIEW` / `DROP VIEW`

### Security
- `GRANT`, `REVOKE`, `DENY`
- `CREATE LOGIN`, `ALTER LOGIN`, `DROP LOGIN`
- `CREATE USER`, `ALTER USER`, `DROP USER`

### Dangerous Administrative Commands
- `KILL` — Do not kill sessions
- `SHUTDOWN` — Do not shut down the server
- `BACKUP` / `RESTORE` — Not in scope
- `DBCC SHRINKFILE` / `DBCC SHRINKDATABASE` — Do not shrink files
- `DBCC CHECKDB ... REPAIR_*` — Do not use repair options

## Validation Procedure

Before executing any statement:

1. **Read the statement completely.**
2. **Classify it**: Is it in the ALLOWED or FORBIDDEN list?
3. **If ALLOWED**: Proceed with execution.
4. **If FORBIDDEN**: Do NOT execute. Instead:
   - Log in the summary that this action was skipped due to safety constraints.
   - Note what the recommended action was.
   - Suggest that a human DBA perform this action manually.
5. **If UNCERTAIN**: Treat as FORBIDDEN. Do not execute. Log the uncertainty.

## Special Handling for Drop-Indexes.sql

The DatabaseAdministrator may create a `Drop-Indexes.sql` file recommending index removals. You must:

1. **Read the file** to understand which indexes are recommended for removal and why.
2. **DO NOT execute** any DROP INDEX statements.
3. **Document in the summary** that index drops were recommended but not executed.
4. **Note** that a human DBA should review and execute these manually.

## Pre-Execution Checklist

Before executing any modification script:

- [ ] Read the full script and understood all statements
- [ ] Verified all statements are in the ALLOWED list
- [ ] Removed or skipped any FORBIDDEN statements
- [ ] Captured current state for rollback documentation
- [ ] Prepared verification queries
