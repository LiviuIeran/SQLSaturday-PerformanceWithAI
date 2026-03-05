# SQLSaturday — Performance with AI

AI-powered SQL Server DBA agents for automated performance analysis and remediation.

## What This Is

Two GitHub Copilot agents that work together to diagnose and fix SQL Server performance problems:

| Agent | Role | Access Level |
|---|---|---|
| **DatabaseAdministrator** | Analyze queries, execution plans, and server health | READ-ONLY |
| **DBASolutionChecker** | Execute fixes and verify results | LIMITED WRITE |

## Quick Start

### Option 1: Analyze a specific query
Open VS Code Copilot Chat and use the **DatabaseAdministrator** prompt:
```
Analyze this query for performance problems:
EXEC dbo.Demo1_DashboardQuery @StartDate = '2016-01-01', @EndDate = '2017-12-31';
```

### Option 2: Investigate server slowness
```
The server is running slow, investigate what's wrong.
```

### Option 3: Full workflow (analyze + fix + verify)
Use the **DBA-Full-Workflow** prompt to run both agents in sequence.

## Architecture

```
.github/
├── prompts/                           ← VS Code Copilot entry points
│   ├── DatabaseAdministrator.prompt.md    (analysis agent)
│   ├── DBASolutionChecker.prompt.md       (fix & verify agent)
│   └── DBA-Full-Workflow.prompt.md        (combined workflow)
├── agents/                            ← Agent instructions, skills & workflows
│   ├── DatabaseAdministrator/
│   ├── DBASolutionChecker/
│   └── workflows/
└── copilot-instructions.md            ← Global custom instructions

Requests/                              ← Output: one folder per case
└── Case number X/
```

## Scenarios

### Scenario 1 — Query & Stored Procedure Analysis
Provide a SQL query or stored procedure. The agents will:
1. Run it with `SET STATISTICS IO/TIME ON` to capture baseline metrics
2. Capture and analyze the execution plan
3. Check existing indexes for duplicates and gaps
4. Produce an analysis report + ready-to-run fix scripts
5. Execute the fixes and verify improvement

### Scenario 2 — Server Performance Investigation
Report general slowness. The agents will:
1. Analyze wait statistics, top queries, missing indexes, blocking, memory, CPU, TempDB
2. Identify the root cause category
3. If specific problem queries are found, apply Scenario 1 to each
4. Produce a server health report + fix scripts
5. Execute approved fixes and verify improvement

## Safety Constraints

- **DatabaseAdministrator**: Cannot execute any CREATE, ALTER, DROP, INSERT, UPDATE, DELETE
- **DBASolutionChecker**: Can CREATE INDEX, UPDATE STATISTICS, ALTER PROCEDURE, sp_configure. Cannot DROP anything
- All scripts include `IF NOT EXISTS` / `IF EXISTS` guards
- Duplicate index detection before recommending new indexes

## Prerequisites

- VS Code with GitHub Copilot extension
- MCP database servers configured in `.vscode/mcp.json`
- SQL Server instance with StackOverflow database