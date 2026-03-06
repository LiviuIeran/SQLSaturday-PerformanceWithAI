-- ============================================================
-- Case 2: Update Statistics for SQLQueryDemo2.sql
-- Target: dbo.Votes — StackOverflow database
-- ============================================================

-- Current auto-created statistics on Votes are sampled at only 0.47%
-- (703,704 rows out of 150,784,380).
-- PK_Votes__Id statistic last updated: 2025-06-10 (9+ months ago).
-- FULLSCAN will improve cardinality estimates for all queries on this table.

UPDATE STATISTICS [dbo].[Votes] WITH FULLSCAN;
GO
