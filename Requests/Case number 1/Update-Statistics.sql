-- =====================================================
-- Update-Statistics.sql
-- Case: Case number 1
-- Date: 2026-03-05
-- Purpose: Update statistics with FULLSCAN for better cardinality estimates
-- =====================================================

-- =====================================================
-- Posts table: Auto-created stats have only 0.57% sample rate
-- Current stats: _WA_Sys_00000008 (CreationDate), _WA_Sys_0000000E (OwnerUserId), _WA_Sys_00000010 (PostTypeId)
-- FULLSCAN will give accurate distribution data for 40.7M rows
-- =====================================================
UPDATE STATISTICS [dbo].[Posts] WITH FULLSCAN;
PRINT 'Updated all statistics on dbo.Posts with FULLSCAN';
GO

-- =====================================================
-- Comments table: Auto-created stats have only 0.49% sample rate
-- Current stats: _WA_Sys_00000002 (CreationDate), _WA_Sys_00000003 (PostId)
-- FULLSCAN will give accurate distribution data for 66.4M rows
-- =====================================================
UPDATE STATISTICS [dbo].[Comments] WITH FULLSCAN;
PRINT 'Updated all statistics on dbo.Comments with FULLSCAN';
GO

-- =====================================================
-- Users table: Auto-created stats have 1.82% sample rate
-- Current stats: _WA_Sys_00000004 (CreationDate), _WA_Sys_0000000A (Reputation)
-- FULLSCAN will give accurate distribution for 8.9M rows
-- =====================================================
UPDATE STATISTICS [dbo].[Users] WITH FULLSCAN;
PRINT 'Updated all statistics on dbo.Users with FULLSCAN';
GO

-- =====================================================
-- Verification: Confirm statistics were updated
-- =====================================================
SELECT 
    OBJECT_NAME(s.object_id) AS table_name,
    s.name AS stat_name,
    sp.last_updated,
    sp.rows,
    sp.rows_sampled,
    CAST(sp.rows_sampled * 100.0 / NULLIF(sp.rows, 0) AS DECIMAL(10,2)) AS sample_pct
FROM sys.stats s
CROSS APPLY sys.dm_db_stats_properties(s.object_id, s.stats_id) sp
WHERE s.object_id IN (OBJECT_ID('dbo.Users'), OBJECT_ID('dbo.Posts'), OBJECT_ID('dbo.Comments'))
ORDER BY OBJECT_NAME(s.object_id), s.name;
GO
