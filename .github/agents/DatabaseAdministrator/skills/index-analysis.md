---
copilot-file: skill
agent: DatabaseAdministrator
skill: index-analysis
---

# Skill: Index Analysis

## Purpose
Analyze existing indexes, detect duplicates and overlaps, and recommend new indexes safely.

## Check Existing Indexes on a Table

Before recommending any new index, ALWAYS run this query first:

```sql
SELECT 
    i.name AS index_name,
    i.index_id,
    i.type_desc,
    i.is_unique,
    i.is_primary_key,
    STRING_AGG(
        CASE WHEN ic.is_included_column = 0 
             THEN c.name + CASE WHEN ic.is_descending_key = 1 THEN ' DESC' ELSE '' END
             ELSE NULL 
        END, ', '
    ) WITHIN GROUP (ORDER BY ic.key_ordinal) AS key_columns,
    STRING_AGG(
        CASE WHEN ic.is_included_column = 1 THEN c.name ELSE NULL END, ', '
    ) WITHIN GROUP (ORDER BY ic.index_column_id) AS included_columns,
    ps.row_count,
    CAST(ps.reserved_page_count * 8.0 / 1024 AS DECIMAL(12,2)) AS size_mb
FROM sys.indexes i
JOIN sys.index_columns ic ON i.object_id = ic.object_id AND i.index_id = ic.index_id
JOIN sys.columns c ON ic.object_id = c.object_id AND ic.column_id = c.column_id
LEFT JOIN sys.dm_db_partition_stats ps ON i.object_id = ps.object_id AND i.index_id = ps.index_id
WHERE i.object_id = OBJECT_ID('dbo.TableName')
GROUP BY i.name, i.index_id, i.type_desc, i.is_unique, i.is_primary_key, ps.row_count, ps.reserved_page_count
ORDER BY i.index_id;
```

Replace `'dbo.TableName'` with the actual table name.

## Detect Duplicate Indexes

Two indexes are duplicates if they have the same key columns in the same order. Run this to find duplicates across the database:

```sql
;WITH IndexDetails AS (
    SELECT 
        OBJECT_NAME(i.object_id) AS table_name,
        i.name AS index_name,
        i.index_id,
        i.type_desc,
        STRING_AGG(
            CASE WHEN ic.is_included_column = 0 
                 THEN c.name + CASE WHEN ic.is_descending_key = 1 THEN ' DESC' ELSE '' END
                 ELSE NULL 
            END, ', '
        ) WITHIN GROUP (ORDER BY ic.key_ordinal) AS key_columns,
        STRING_AGG(
            CASE WHEN ic.is_included_column = 1 THEN c.name ELSE NULL END, ', '
        ) WITHIN GROUP (ORDER BY ic.index_column_id) AS included_columns
    FROM sys.indexes i
    JOIN sys.index_columns ic ON i.object_id = ic.object_id AND i.index_id = ic.index_id
    JOIN sys.columns c ON ic.object_id = c.object_id AND ic.column_id = c.column_id
    WHERE OBJECTPROPERTY(i.object_id, 'IsUserTable') = 1
        AND i.index_id > 0
    GROUP BY i.object_id, i.name, i.index_id, i.type_desc
)
SELECT 
    a.table_name,
    a.index_name AS index_1,
    b.index_name AS index_2,
    a.key_columns,
    a.included_columns AS index_1_includes,
    b.included_columns AS index_2_includes
FROM IndexDetails a
JOIN IndexDetails b 
    ON a.table_name = b.table_name 
    AND a.key_columns = b.key_columns 
    AND a.index_name < b.index_name;
```

## Detect Overlapping Indexes

An index A is a left-subset of index B if A's key columns match the leading columns of B:

```sql
;WITH IndexKeys AS (
    SELECT 
        i.object_id,
        OBJECT_NAME(i.object_id) AS table_name,
        i.name AS index_name,
        i.index_id,
        STRING_AGG(c.name, ', ') WITHIN GROUP (ORDER BY ic.key_ordinal) AS key_columns,
        COUNT(*) AS key_column_count
    FROM sys.indexes i
    JOIN sys.index_columns ic ON i.object_id = ic.object_id AND i.index_id = ic.index_id
    JOIN sys.columns c ON ic.object_id = c.object_id AND ic.column_id = c.column_id
    WHERE ic.is_included_column = 0
        AND OBJECTPROPERTY(i.object_id, 'IsUserTable') = 1
        AND i.index_id > 0
    GROUP BY i.object_id, i.name, i.index_id
)
SELECT 
    a.table_name,
    a.index_name AS narrow_index,
    a.key_columns AS narrow_keys,
    b.index_name AS wider_index,
    b.key_columns AS wider_keys
FROM IndexKeys a
JOIN IndexKeys b 
    ON a.object_id = b.object_id 
    AND a.index_name <> b.index_name
    AND a.key_column_count < b.key_column_count
    AND b.key_columns LIKE a.key_columns + ',%';
```

## Index Recommendation Format

When recommending a new index, always use this format with `IF NOT EXISTS`:

```sql
-- Purpose: [Explain what query/problem this index addresses]
-- Expected impact: [Describe expected improvement]
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes 
    WHERE object_id = OBJECT_ID('dbo.TableName') 
    AND name = 'IX_TableName_Column1_Column2'
)
BEGIN
    CREATE NONCLUSTERED INDEX [IX_TableName_Column1_Column2]
    ON [dbo].[TableName] ([Column1], [Column2])
    INCLUDE ([Column3], [Column4])
    WITH (ONLINE = ON, SORT_IN_TEMPDB = ON);
    PRINT 'Created index IX_TableName_Column1_Column2';
END
ELSE
BEGIN
    PRINT 'Index IX_TableName_Column1_Column2 already exists — skipped.';
END
GO
```

## Index Naming Convention

Use the pattern: `IX_TableName_KeyCol1_KeyCol2`

- Prefix: `IX_`
- Table name (without schema)
- Key columns in order, separated by underscores
- Keep it readable but not excessively long

## Rules

1. **ALWAYS check existing indexes** before recommending new ones.
2. **NEVER recommend a duplicate** of an existing index.
3. **Flag overlapping indexes** — the narrower one may be removable.
4. **Include IF NOT EXISTS** guards in all creation scripts.
5. **Add ONLINE = ON** where supported (Enterprise/Developer edition).
6. **Add SORT_IN_TEMPDB = ON** to reduce impact during creation.
7. **Comment each index** with its purpose and expected impact.
8. **Consider index maintenance overhead** — each new index adds write cost. Only recommend indexes with clear, measurable benefit.
