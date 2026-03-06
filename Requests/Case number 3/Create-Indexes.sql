-- ============================================================
-- Case 3: Missing Index Creation Scripts
-- Database: StackOverflow
-- Date: March 6, 2026
-- 
-- Execute in order of priority (highest impact first).
-- All scripts include IF NOT EXISTS guards.
-- ============================================================

-- ============================================================
-- Priority 1: Votes.PostId + VoteTypeId (Impact: 2,065,994)
-- Supports: Vote count queries, VoteStats aggregation, 
--           PostId lookups on Votes table (302M rows)
-- ============================================================
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes 
    WHERE object_id = OBJECT_ID('dbo.Votes') 
    AND name = 'IX_Votes_PostId_VoteTypeId'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_Votes_PostId_VoteTypeId
    ON dbo.Votes (PostId, VoteTypeId)
    INCLUDE (CreationDate);
    PRINT 'Created IX_Votes_PostId_VoteTypeId on dbo.Votes';
END
GO

-- ============================================================
-- Priority 2: Posts.LastEditorDisplayName (Impact: 4,141,873)
-- Supports: Sum ViewCount by LastEditorDisplayName query
--           (avg 11.2M reads per execution)
-- ============================================================
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes 
    WHERE object_id = OBJECT_ID('dbo.Posts') 
    AND name = 'IX_Posts_LastEditorDisplayName'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_Posts_LastEditorDisplayName
    ON dbo.Posts (LastEditorDisplayName)
    INCLUDE (ViewCount);
    PRINT 'Created IX_Posts_LastEditorDisplayName on dbo.Posts';
END
GO

-- ============================================================
-- Priority 3: Posts.ClosedDate, CommunityOwnedDate, PostTypeId
-- (Impact: 4,975,008)
-- Supports: Top users by average answer score query
--           (avg 11.3M reads per execution)
-- ============================================================
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes 
    WHERE object_id = OBJECT_ID('dbo.Posts') 
    AND name = 'IX_Posts_PostTypeId_ClosedDate_CommunityOwnedDate'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_Posts_PostTypeId_ClosedDate_CommunityOwnedDate
    ON dbo.Posts (PostTypeId, ClosedDate, CommunityOwnedDate)
    INCLUDE (OwnerUserId, Score);
    PRINT 'Created IX_Posts_PostTypeId_ClosedDate_CommunityOwnedDate on dbo.Posts';
END
GO

-- ============================================================
-- Priority 4: Comments.UserId (Impact: 413,875)
-- Supports: Comment count by score for a user
--           (avg 2.8M reads per execution)
-- ============================================================
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes 
    WHERE object_id = OBJECT_ID('dbo.Comments') 
    AND name = 'IX_Comments_UserId'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_Comments_UserId
    ON dbo.Comments (UserId)
    INCLUDE (Score);
    PRINT 'Created IX_Comments_UserId on dbo.Comments';
END
GO

-- ============================================================
-- Priority 5: Votes.VoteTypeId (Impact: 332,650)
-- Supports: Queries filtering by VoteTypeId
-- ============================================================
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes 
    WHERE object_id = OBJECT_ID('dbo.Votes') 
    AND name = 'IX_Votes_VoteTypeId'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_Votes_VoteTypeId
    ON dbo.Votes (VoteTypeId)
    INCLUDE (PostId);
    PRINT 'Created IX_Votes_VoteTypeId on dbo.Votes';
END
GO

-- ============================================================
-- Priority 6: Posts.AcceptedAnswerId (Impact: 230,417)
-- Supports: Accepted answer joins and lookups
-- ============================================================
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes 
    WHERE object_id = OBJECT_ID('dbo.Posts') 
    AND name = 'IX_Posts_AcceptedAnswerId'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_Posts_AcceptedAnswerId
    ON dbo.Posts (AcceptedAnswerId)
    INCLUDE (OwnerUserId);
    PRINT 'Created IX_Posts_AcceptedAnswerId on dbo.Posts';
END
GO

-- ============================================================
-- Priority 7: Users.Reputation, UpVotes (Impact: 81,205)
-- Supports: User filtering by reputation and vote counts
-- ============================================================
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes 
    WHERE object_id = OBJECT_ID('dbo.Users') 
    AND name = 'IX_Users_Reputation_UpVotes'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_Users_Reputation_UpVotes
    ON dbo.Users (Reputation, UpVotes)
    INCLUDE (DownVotes);
    PRINT 'Created IX_Users_Reputation_UpVotes on dbo.Users';
END
GO

-- ============================================================
-- Priority 8: Users.DisplayName (Impact: 21,599)
-- Supports: User lookups by display name
-- ============================================================
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes 
    WHERE object_id = OBJECT_ID('dbo.Users') 
    AND name = 'IX_Users_DisplayName'
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_Users_DisplayName
    ON dbo.Users (DisplayName);
    PRINT 'Created IX_Users_DisplayName on dbo.Users';
END
GO
