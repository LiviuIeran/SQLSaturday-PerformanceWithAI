# Manual Changes — Case 3

**Date**: March 6, 2026  
**Database**: StackOverflow

These changes require `sysadmin` privileges and some may require a SQL Server restart.

---

## 1. Increase Max Server Memory (CRITICAL)

**Current**: 8,192 MB (8 GB)  
**Recommended**: 32,768 MB (32 GB) minimum; 65,536 MB (64 GB) or more preferred  

**Rationale**: The database is 143 GB. With 8 GB max memory, Page Life Expectancy is **0 seconds** — the buffer pool cannot retain any data pages. This forces every query to read from disk, which is the #1 performance bottleneck.

**Steps**:
1. Verify the server has sufficient physical RAM (at least 40 GB total to allow 32 GB for SQL Server + OS overhead)
2. Execute the following:

```sql
-- Check current physical memory
SELECT physical_memory_kb / 1024 AS physical_memory_mb 
FROM sys.dm_os_sys_info;

-- Set max server memory (adjust value based on available RAM)
-- Leave at least 4-8 GB for the OS
EXEC sp_configure 'show advanced options', 1;
RECONFIGURE;
EXEC sp_configure 'max server memory (MB)', 32768;
RECONFIGURE;
```

3. Verify PLE improves after the change:
```sql
SELECT cntr_value AS PLE_seconds
FROM sys.dm_os_performance_counters
WHERE counter_name = 'Page life expectancy'
  AND object_name LIKE '%Buffer Manager%';
```

**No restart required** — this takes effect immediately.

---

## 2. Enable "Optimize for Ad Hoc Workloads"

**Current**: OFF  
**Recommended**: ON

**Rationale**: Ad hoc queries (like those from the StackOverflow data explorer) generate single-use plans that bloat the plan cache. This setting stores only a stub on first execution, saving memory.

**Steps**:
```sql
EXEC sp_configure 'show advanced options', 1;
RECONFIGURE;
EXEC sp_configure 'optimize for ad hoc workloads', 1;
RECONFIGURE;
```

**No restart required.**

---

## 3. Review MAXDOP and Cost Threshold for Parallelism

**Current**: MAXDOP = 4, Cost Threshold = 50

These are reasonable values. However, given that CXPACKET/CXCONSUMER waits are present (likely from table scans on massive tables), monitor after index creation:

- If parallelism waits persist after adding indexes, consider raising Cost Threshold to 75
- MAXDOP = 4 is appropriate for the 8-scheduler configuration

**No change recommended at this time** — re-evaluate after indexes are created.

---

## Execution Order

1. **Create indexes** (`Create-Indexes.sql`) — highest impact, addresses root cause
2. **Update statistics** (`Update-Statistics.sql`) — ensures optimizer uses correct cardinality
3. **Increase max server memory** (this file, Step 1) — addresses memory starvation
4. **Enable optimize for ad hoc workloads** (this file, Step 2) — reduces plan cache bloat
