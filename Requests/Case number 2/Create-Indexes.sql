-- ============================================================
-- Case 2: Create Indexes for SQLQueryDemo2.sql
-- Target: dbo.Votes — StackOverflow database
-- ============================================================

-- Index 1: Nonclustered index on Votes.CreationDate
-- Purpose: Eliminate clustered index scan on 150.8M rows.
--          Enables index SEEK on CreationDate range filter,
--          reducing reads from 150.8M to ~10.6M rows.
-- Optimizer missing index impact: 30.46%
-- Columns:
--   Key: CreationDate (range filter)
--   Include: PostId (join), BountyAmount (aggregate)

IF NOT EXISTS (
    SELECT 1 FROM sys.indexes 
    WHERE object_id = OBJECT_ID('dbo.Votes') 
      AND name = 'IX_Votes_CreationDate_PostId_BountyAmount'
)
BEGIN
    CREATE NONCLUSTERED INDEX [IX_Votes_CreationDate_PostId_BountyAmount]
    ON [dbo].[Votes] ([CreationDate])
    INCLUDE ([PostId], [BountyAmount]);
END;
GO
