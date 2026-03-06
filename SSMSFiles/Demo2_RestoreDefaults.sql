execute [dbo].[DropIndexes] 
GO

EXEC sp_configure 'max degree of parallelism', 1; --10
RECONFIGURE;