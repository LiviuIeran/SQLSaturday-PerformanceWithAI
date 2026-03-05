# Case 2 — Manual Configuration Changes

## Change MAXDOP to Allow Parallelism

### Current Configuration

| Setting | Current Value | Recommended Value |
|---|---|---|
| `max degree of parallelism` | 1 | 4 |
| `cost threshold for parallelism` | 5 | 50 |

### Context

The server has **20 logical CPUs** but MAXDOP is set to 1, forcing all queries — including this one with a plan cost of **2,250.73** — to execute on a single thread.

### Recommended Changes

```sql
-- Step 1: Set MAXDOP to 4 (common recommendation: CPUs / 4, or NUMA node cores)
EXEC sp_configure 'show advanced options', 1;
RECONFIGURE;

EXEC sp_configure 'max degree of parallelism', 4;
RECONFIGURE;

-- Step 2: Raise cost threshold for parallelism (default 5 is too low)
-- This prevents trivial queries from going parallel unnecessarily
EXEC sp_configure 'cost threshold for parallelism', 50;
RECONFIGURE;
```

### Impact Assessment

- **This query**: With MAXDOP 4, the hash join and scans can execute across 4 threads. Expected elapsed time reduction: **4-8x** (from ~17s to ~2-4s).
- **Server-wide**: Better CPU utilization. The raised cost threshold (50) prevents small queries from incurring parallel overhead.

### Risk

- **Low risk**: MAXDOP 4 is conservative. Increasing parallelism is a well-established best practice for OLTP/mixed workloads.
- **Reversible**: Can be reverted with `EXEC sp_configure 'max degree of parallelism', 1; RECONFIGURE;`
- **Testing**: Monitor for increased CPU utilization after the change. If the server is already CPU-bound, consider MAXDOP 2 instead.
