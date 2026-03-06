-- =====================================================
-- Create-Indexes.sql
-- Case: Case number 1
-- Date: 2026-03-05
-- Purpose: Create missing indexes for Demo1_DashboardQuery
-- =====================================================

-- =====================================================
-- Index 1: Posts - Covering index for OwnerUserId + PostTypeId + CreationDate
-- Purpose: Eliminates Clustered Index Scan on Posts (40.7M rows)
-- The optimizer suggested this with 78.4% impact
-- Key columns support: JOIN on OwnerUserId, filter on PostTypeId = 1, range on CreationDate
-- INCLUDE columns cover: AcceptedAnswerId, Score, ViewCount (needed by aggregates)
-- Expected impact: ~78% plan cost reduction for Posts access
-- =====================================================
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes 
    WHERE object_id = OBJECT_ID('dbo.Posts') 
    AND name = 'IX_Posts_OwnerUserId_PostTypeId_CreationDate'
)
BEGIN
    CREATE NONCLUSTERED INDEX [IX_Posts_OwnerUserId_PostTypeId_CreationDate]
    ON [dbo].[Posts] ([OwnerUserId], [PostTypeId], [CreationDate])
    INCLUDE ([AcceptedAnswerId], [Score], [ViewCount])
    WITH (ONLINE = ON, SORT_IN_TEMPDB = ON);
    PRINT 'Created index IX_Posts_OwnerUserId_PostTypeId_CreationDate on dbo.Posts';
END
ELSE
BEGIN
    PRINT 'Index IX_Posts_OwnerUserId_PostTypeId_CreationDate already exists — skipped.';
END
GO

-- =====================================================
-- Index 2: Comments - Covering index for PostId + CreationDate
-- Purpose: Eliminates Clustered Index Scan on Comments (66.4M rows)
-- The optimizer suggested this with 20.1% impact
-- Key columns support: JOIN on PostId, range filter on CreationDate
-- Expected impact: ~20% plan cost reduction for Comments access
-- =====================================================
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes 
    WHERE object_id = OBJECT_ID('dbo.Comments') 
    AND name = 'IX_Comments_PostId_CreationDate'
)
BEGIN
    CREATE NONCLUSTERED INDEX [IX_Comments_PostId_CreationDate]
    ON [dbo].[Comments] ([PostId], [CreationDate])
    WITH (ONLINE = ON, SORT_IN_TEMPDB = ON);
    PRINT 'Created index IX_Comments_PostId_CreationDate on dbo.Comments';
END
ELSE
BEGIN
    PRINT 'Index IX_Comments_PostId_CreationDate already exists — skipped.';
END
GO

-- =====================================================
-- Verification: Confirm indexes were created
-- =====================================================
SELECT 
    OBJECT_NAME(i.object_id) AS table_name,
    i.name AS index_name,
    i.type_desc
FROM sys.indexes i
WHERE (i.object_id = OBJECT_ID('dbo.Posts') AND i.name = 'IX_Posts_OwnerUserId_PostTypeId_CreationDate')
   OR (i.object_id = OBJECT_ID('dbo.Comments') AND i.name = 'IX_Comments_PostId_CreationDate');
GO
