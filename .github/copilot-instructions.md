# Global Copilot Instructions — SQL Server Performance with AI

## Project Overview

This workspace contains AI-powered SQL Server DBA agents that analyze and fix performance problems against a StackOverflow database via MCP (Model Context Protocol).

## Available Agents

### DatabaseAdministrator
- **Prompt**: `.github/prompts/DatabaseAdministrator.prompt.md`
- **Purpose**: READ-ONLY performance analysis of queries and server health
- **Cannot**: Execute any DDL/DML that modifies the database

### DBASolutionChecker
- **Prompt**: `.github/prompts/DBASolutionChecker.prompt.md`
- **Purpose**: Execute approved fix scripts and verify results
- **Can**: Create indexes, update statistics, alter stored procedures, change server settings
- **Cannot**: Drop any objects, modify data, or alter table schemas

### DBA Full Workflow
- **Prompt**: `.github/prompts/DBA-Full-Workflow.prompt.md`
- **Purpose**: End-to-end workflow combining both agents

## MCP Database Connections

The workspace has MCP servers configured in `.vscode/mcp.json`:
- **stackoverflow-dbhub**: StackOverflow database (primary target for analysis)
- **sqlsaturday2026-dbhub**: SQLSaturday2026 database
- **fabricday2025-dbhub**: FabricDay2025 database

## Folder Structure

```
├── .github/
│   ├── prompts/                          # VS Code Copilot prompt files (entry points)
│   │   ├── DatabaseAdministrator.prompt.md
│   │   ├── DBASolutionChecker.prompt.md
│   │   └── DBA-Full-Workflow.prompt.md
│   ├── agents/                           # Agent instructions, skills & workflows
│   │   ├── DatabaseAdministrator/            # Analysis agent supporting files
│   │   │   ├── instructions.md
│   │   │   ├── skills/
│   │   │   │   ├── query-analysis.md
│   │   │   │   ├── server-performance-analysis.md
│   │   │   │   ├── execution-plan-analysis.md
│   │   │   │   ├── index-analysis.md
│   │   │   │   └── safety-rules.md
│   │   │   └── workflows/
│   │   │       ├── scenario1-query-analysis.md
│   │   │       └── scenario2-server-performance.md
│   │   ├── DBASolutionChecker/               # Fix & verify agent supporting files
│   │   │   ├── instructions.md
│   │   │   ├── skills/
│   │   │   │   ├── solution-execution.md
│   │   │   │   ├── result-comparison.md
│   │   │   │   └── safety-rules.md
│   │   │   └── workflows/
│   │   │       └── verify-and-fix.md
│   │   └── workflows/
│   │       └── full-dba-workflow.md              # Combined workflow documentation
│   └── copilot-instructions.md           # This file
├── Requests/                             # Output directory for case folders
│   └── Case number 1/                   # Created per analysis request
│       ├── Analysis-Summary.md
│       ├── Create-Indexes.sql
│       └── Solution-Verification-Summary.md
├── SSMSFiles/                            # SQL files from SSMS
│   └── SQLQueryDemo1.sql
└── README.md
```

## Case Folder Convention

All agent output goes into `Requests/Case number X/` where X is sequential starting at 1. Agents must check existing folders to determine the next number.

## Key Safety Rules

1. **DatabaseAdministrator** is strictly read-only — no CREATE, DROP, ALTER, INSERT, UPDATE, DELETE.
2. **DBASolutionChecker** has limited write — can CREATE INDEX, UPDATE STATISTICS, ALTER PROCEDURE, sp_configure. Cannot DROP anything.
3. All index scripts must include `IF NOT EXISTS` guards.
4. All drop scripts must include `IF EXISTS` guards.
5. Duplicate indexes must be checked before recommending new ones.
