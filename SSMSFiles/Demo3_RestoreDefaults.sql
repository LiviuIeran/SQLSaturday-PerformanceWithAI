execute [dbo].[DropIndexes] 
GO

EXEC sp_configure 'max server memory (MB)', 8192;
RECONFIGURE;