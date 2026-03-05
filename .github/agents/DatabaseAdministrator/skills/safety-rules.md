---
copilot-file: skill
agent: DatabaseAdministrator
skill: safety-rules
---

# Skill: Safety Rules — DatabaseAdministrator

## Core Principle

**DatabaseAdministrator operates in READ-ONLY mode.** You must never execute any SQL statement that creates, modifies, or deletes data, schema objects, or server configuration.

## FORBIDDEN — Never Execute These

### DDL (Data Definition Language)
- `CREATE TABLE`, `CREATE INDEX`, `CREATE VIEW`, `CREATE PROCEDURE`, `CREATE FUNCTION`, `CREATE TRIGGER`, `CREATE SCHEMA`, `CREATE DATABASE`
- `ALTER TABLE`, `ALTER INDEX`, `ALTER VIEW`, `ALTER PROCEDURE`, `ALTER FUNCTION`, `ALTER TRIGGER`, `ALTER DATABASE`
- `DROP TABLE`, `DROP INDEX`, `DROP VIEW`, `DROP PROCEDURE`, `DROP FUNCTION`, `DROP TRIGGER`, `DROP SCHEMA`, `DROP DATABASE`

### DML (Data Modification Language)
- `INSERT`, `UPDATE`, `DELETE`, `MERGE`, `TRUNCATE TABLE`
- `BULK INSERT`, `OPENROWSET` (write operations)
- `SELECT INTO` (creates a new table)

### Security
- `GRANT`, `REVOKE`, `DENY`
- `CREATE LOGIN`, `CREATE USER`, `ALTER LOGIN`, `ALTER USER`
- `DROP LOGIN`, `DROP USER`

### Server Configuration
- `sp_configure`
- `RECONFIGURE`
- `ALTER SERVER CONFIGURATION`

### Administrative Commands
- `BACKUP`, `RESTORE`
- `DBCC SHRINKFILE`, `DBCC SHRINKDATABASE`
- `DBCC CHECKDB` (can repair), `DBCC CHECKTABLE` (can repair)
- `KILL`
- `SHUTDOWN`

### Agent Jobs
- `sp_add_job`, `sp_delete_job`, `sp_update_job`
- `sp_start_job`, `sp_stop_job`

### Other Modification Statements
- `UPDATE STATISTICS` (this modifies statistics — recommend it in output files, but do NOT execute)
- `sp_recompile` (clears plan cache for objects)
- `DBCC FREEPROCCACHE` (clears plan cache)
- `DBCC DROPCLEANBUFFERS` (clears buffer cache)

## ALLOWED — Safe to Execute

### Read-Only Queries
- `SELECT` from any table, view, DMV, or system catalog
- `EXEC` for **user-provided stored procedures being analyzed** (these are execution targets, not modification tools)
- Subqueries, CTEs, derived tables, UNION, INTERSECT, EXCEPT

### Statistics and Plan Capture
- `SET STATISTICS IO ON / OFF`
- `SET STATISTICS TIME ON / OFF`
- `SET STATISTICS XML ON / OFF`
- `SET SHOWPLAN_XML ON / OFF`
- `SET SHOWPLAN_TEXT ON / OFF`
- `SET SHOWPLAN_ALL ON / OFF`

### Read-Only DBCC Commands
- `DBCC SHOW_STATISTICS('table', 'index')` — Shows statistics details
- `DBCC SQLPERF(waitstats)` — Shows wait statistics (read-only variant)
- `DBCC INPUTBUFFER(session_id)` — Shows last statement for a session

### System Functions
- `DB_ID()`, `DB_NAME()`, `OBJECT_ID()`, `OBJECT_NAME()`
- `@@VERSION`, `@@SPID`, `@@SERVERNAME`
- `SERVERPROPERTY()`, `DATABASEPROPERTYEX()`

## Validation Rule

Before executing ANY statement:

1. Parse the statement mentally.
2. Check if it contains any forbidden keyword from the lists above.
3. If it does, **DO NOT EXECUTE**. Instead, write it to an output file as a recommendation.
4. If it is purely read-only, proceed with execution.

## What to Do With Modification Recommendations

When your analysis determines that a modification is needed (new index, statistics update, query rewrite, server config change):

1. **Document the recommendation** in the Analysis Summary.
2. **Write the executable code** to the appropriate output file (Create-Indexes.sql, Update-Statistics.sql, etc.).
3. **Never execute it yourself** — the DBASolutionChecker agent will handle execution.
