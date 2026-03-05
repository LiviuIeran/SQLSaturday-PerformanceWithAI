---
copilot-file: skill
agent: DatabaseAdministrator
skill: server-performance-analysis
---

# Skill: Server Performance Analysis

## Purpose
Diagnose overall SQL Server performance issues when the server is reported as slow.

## Diagnostic Query Library

### 1. Wait Statistics Analysis

Identify what the server is waiting on most:

```sql
SELECT TOP 20
    wait_type,
    wait_time_ms,
    waiting_tasks_count,
    CASE WHEN waiting_tasks_count > 0 
         THEN wait_time_ms / waiting_tasks_count 
         ELSE 0 
    END AS avg_wait_time_ms,
    signal_wait_time_ms,
    wait_time_ms - signal_wait_time_ms AS resource_wait_time_ms,
    CAST(100.0 * wait_time_ms / SUM(wait_time_ms) OVER() AS DECIMAL(5,2)) AS pct_of_total
FROM sys.dm_os_wait_stats
WHERE wait_type NOT IN (
    'SLEEP_TASK', 'BROKER_TASK_STOP', 'BROKER_EVENTHANDLER',
    'CLR_SEMAPHORE', 'CLR_AUTO_EVENT', 'DISPATCHER_QUEUE_SEMAPHORE',
    'FT_IFTS_SCHEDULER_IDLE_WAIT', 'XE_DISPATCHER_WAIT',
    'XE_TIMER_EVENT', 'SQLTRACE_BUFFER_FLUSH', 'WAITFOR',
    'BROKER_TO_FLUSH', 'BROKER_RECEIVE_WAITFOR', 'ONDEMAND_TASK_QUEUE',
    'DBMIRROR_EVENTS_QUEUE', 'DBMIRRORING_CMD', 'DIRTY_PAGE_POLL',
    'HADR_FILESTREAM_IOMGR_IOCOMPLETION', 'LAZYWRITER_SLEEP',
    'SQLTRACE_INCREMENTAL_FLUSH_SLEEP', 'REQUEST_FOR_DEADLOCK_SEARCH',
    'LOGMGR_QUEUE', 'CHECKPOINT_QUEUE', 'XE_DISPATCHER_JOIN',
    'SP_SERVER_DIAGNOSTICS_SLEEP', 'BROKER_TRANSMITTER',
    'PREEMPTIVE_OS_GETPROCADDRESS', 'PREEMPTIVE_OS_AUTHENTICATIONOPS',
    'PREEMPTIVE_OS_AUTHORIZATIONOPS'
)
AND wait_time_ms > 0
ORDER BY wait_time_ms DESC;
```

#### Wait Type Categories

| Category | Wait Types | Root Cause |
|---|---|---|
| **CPU** | SOS_SCHEDULER_YIELD, THREADPOOL, high signal waits | CPU bottleneck or excessive parallelism |
| **IO** | PAGEIOLATCH_*, WRITELOG, IO_COMPLETION | Disk bottleneck or missing indexes |
| **Memory** | RESOURCE_SEMAPHORE, CMEMTHREAD | Memory pressure or excessive memory grants |
| **Locking** | LCK_M_* | Blocking, long transactions, missing indexes |
| **Network** | ASYNC_NETWORK_IO | Client not consuming results fast enough |
| **TempDB** | PAGELATCH_* on 2:x:x pages | TempDB contention |

### 2. Top Resource-Consuming Queries

```sql
SELECT TOP 20
    qs.total_logical_reads,
    qs.execution_count,
    qs.total_logical_reads / qs.execution_count AS avg_logical_reads,
    qs.total_worker_time / 1000 AS total_cpu_ms,
    qs.total_worker_time / qs.execution_count / 1000 AS avg_cpu_ms,
    qs.total_elapsed_time / 1000 AS total_elapsed_ms,
    qs.total_elapsed_time / qs.execution_count / 1000 AS avg_elapsed_ms,
    SUBSTRING(st.text, (qs.statement_start_offset / 2) + 1,
        ((CASE qs.statement_end_offset
            WHEN -1 THEN DATALENGTH(st.text)
            ELSE qs.statement_end_offset
        END - qs.statement_start_offset) / 2) + 1) AS query_text
FROM sys.dm_exec_query_stats qs
CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle) st
ORDER BY qs.total_logical_reads DESC;
```

Also query by CPU:
```sql
-- Same query but ORDER BY qs.total_worker_time DESC
```

And by duration:
```sql
-- Same query but ORDER BY qs.total_elapsed_time DESC
```

### 3. Missing Index Recommendations

```sql
SELECT TOP 20
    CONVERT(DECIMAL(18,2), migs.avg_total_user_cost * migs.avg_user_impact * (migs.user_seeks + migs.user_scans)) AS improvement_measure,
    DB_NAME(mid.database_id) AS database_name,
    mid.statement AS table_name,
    mid.equality_columns,
    mid.inequality_columns,
    mid.included_columns,
    migs.user_seeks,
    migs.user_scans,
    migs.avg_total_user_cost,
    migs.avg_user_impact
FROM sys.dm_db_missing_index_groups mig
JOIN sys.dm_db_missing_index_group_stats migs ON mig.index_group_handle = migs.group_handle
JOIN sys.dm_db_missing_index_details mid ON mig.index_handle = mid.index_handle
WHERE mid.database_id = DB_ID()
ORDER BY improvement_measure DESC;
```

### 4. Index Usage Statistics

Find unused indexes (write overhead with no reads):

```sql
SELECT 
    OBJECT_NAME(i.object_id) AS table_name,
    i.name AS index_name,
    i.type_desc,
    ius.user_seeks,
    ius.user_scans,
    ius.user_lookups,
    ius.user_updates,
    ius.last_user_seek,
    ius.last_user_scan,
    ius.last_user_lookup
FROM sys.indexes i
LEFT JOIN sys.dm_db_index_usage_stats ius 
    ON i.object_id = ius.object_id 
    AND i.index_id = ius.index_id 
    AND ius.database_id = DB_ID()
WHERE OBJECTPROPERTY(i.object_id, 'IsUserTable') = 1
    AND i.index_id > 0
    AND i.is_primary_key = 0
    AND i.is_unique_constraint = 0
ORDER BY ius.user_seeks + ius.user_scans + ius.user_lookups ASC;
```

### 5. Blocking Detection

```sql
SELECT 
    r.session_id AS blocked_session,
    r.blocking_session_id AS blocking_session,
    r.wait_type,
    r.wait_time / 1000.0 AS wait_time_sec,
    r.status,
    st.text AS blocked_query,
    bst.text AS blocking_query
FROM sys.dm_exec_requests r
CROSS APPLY sys.dm_exec_sql_text(r.sql_handle) st
LEFT JOIN sys.dm_exec_requests br ON r.blocking_session_id = br.session_id
OUTER APPLY sys.dm_exec_sql_text(br.sql_handle) bst
WHERE r.blocking_session_id > 0;
```

### 6. Memory Pressure Indicators

```sql
-- Page Life Expectancy
SELECT 
    object_name, 
    counter_name, 
    cntr_value AS page_life_expectancy_seconds
FROM sys.dm_os_performance_counters
WHERE counter_name = 'Page life expectancy'
    AND object_name LIKE '%Buffer Manager%';
```

```sql
-- Memory grants pending
SELECT 
    object_name,
    counter_name,
    cntr_value
FROM sys.dm_os_performance_counters
WHERE counter_name IN ('Memory Grants Pending', 'Memory Grants Outstanding')
    AND object_name LIKE '%Memory Manager%';
```

### 7. CPU Pressure Indicators

```sql
SELECT 
    scheduler_id,
    current_tasks_count,
    runnable_tasks_count,
    active_workers_count,
    work_queue_count
FROM sys.dm_os_schedulers
WHERE scheduler_id < 255
    AND status = 'VISIBLE ONLINE';
```

High `runnable_tasks_count` (> 1 consistently) indicates CPU pressure.

### 8. TempDB Contention

```sql
SELECT 
    session_id,
    wait_type,
    wait_duration_ms,
    resource_description
FROM sys.dm_os_waiting_tasks
WHERE wait_type LIKE 'PAGELATCH%'
    AND resource_description LIKE '2:%';
```

### 9. Statistics Freshness

```sql
SELECT 
    OBJECT_NAME(sp.object_id) AS table_name,
    s.name AS stat_name,
    sp.last_updated,
    sp.rows,
    sp.rows_sampled,
    sp.modification_counter,
    CASE WHEN sp.rows > 0 
         THEN CAST(100.0 * sp.modification_counter / sp.rows AS DECIMAL(10,2))
         ELSE 0 
    END AS pct_modified
FROM sys.stats s
CROSS APPLY sys.dm_db_stats_properties(s.object_id, s.stats_id) sp
WHERE OBJECTPROPERTY(s.object_id, 'IsUserTable') = 1
    AND sp.modification_counter > 0
ORDER BY sp.modification_counter DESC;
```

### 10. Currently Running Expensive Queries

```sql
SELECT 
    r.session_id,
    r.status,
    r.command,
    r.cpu_time,
    r.total_elapsed_time / 1000 AS elapsed_sec,
    r.logical_reads,
    r.writes,
    r.wait_type,
    r.wait_time,
    SUBSTRING(st.text, (r.statement_start_offset / 2) + 1,
        ((CASE r.statement_end_offset
            WHEN -1 THEN DATALENGTH(st.text)
            ELSE r.statement_end_offset
        END - r.statement_start_offset) / 2) + 1) AS current_statement
FROM sys.dm_exec_requests r
CROSS APPLY sys.dm_exec_sql_text(r.sql_handle) st
WHERE r.session_id > 50
    AND r.session_id <> @@SPID
ORDER BY r.total_elapsed_time DESC;
```
