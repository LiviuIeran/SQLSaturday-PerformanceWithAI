-- ============================================================
-- Case 3: Update Statistics Scripts
-- Database: StackOverflow
-- Date: March 6, 2026
--
-- Run AFTER creating the indexes in Create-Indexes.sql.
-- Full scan recommended for accurate cardinality estimates
-- on these large tables.
-- ============================================================

-- Update statistics on tables with new indexes
-- Using FULLSCAN for best accuracy on first run after index creation

UPDATE STATISTICS dbo.Votes WITH FULLSCAN;
PRINT 'Updated statistics on dbo.Votes';
GO

UPDATE STATISTICS dbo.Posts WITH FULLSCAN;
PRINT 'Updated statistics on dbo.Posts';
GO

UPDATE STATISTICS dbo.Comments WITH FULLSCAN;
PRINT 'Updated statistics on dbo.Comments';
GO

UPDATE STATISTICS dbo.Users WITH FULLSCAN;
PRINT 'Updated statistics on dbo.Users';
GO
