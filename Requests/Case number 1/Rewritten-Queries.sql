-- =====================================================
-- Rewritten-Queries.sql
-- Case: Case number 1
-- Date: 2026-03-05
-- Purpose: Optimized rewrite of dbo.Demo1_DashboardQuery
-- =====================================================

-- =====================================================
-- ORIGINAL PROCEDURE (for reference):
-- =====================================================
/*
CREATE PROCEDURE [dbo].[Demo1_DashboardQuery]
    @UserId INT = NULL,
    @StartDate DATETIME = '2020-01-01',
    @EndDate DATETIME = '2024-12-31'
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        TOP 100
        u.DisplayName,
        u.Reputation,
        COUNT(DISTINCT p.Id) as QuestionCount,
        COUNT(DISTINCT c.Id) as CommentCount,
        AVG(CAST(p.Score as FLOAT)) as AvgQuestionScore,
        SUM(CASE WHEN p.AcceptedAnswerId IS NOT NULL THEN 1 ELSE 0 END) as AcceptedAnswers,
        MAX(p.ViewCount) as MaxViews,
        u.CreationDate as UserJoinDate
    FROM dbo.Users u
    LEFT JOIN dbo.Posts p ON u.Id = p.OwnerUserId
        AND p.PostTypeId = 1
        AND p.CreationDate BETWEEN @StartDate AND @EndDate
    LEFT JOIN dbo.Comments c ON p.Id = c.PostId
        AND c.CreationDate BETWEEN @StartDate AND @EndDate
    WHERE u.CreationDate BETWEEN @StartDate AND @EndDate
        AND (@UserId IS NULL OR u.Id = @UserId)
        AND u.Reputation > 100
    GROUP BY u.Id, u.DisplayName, u.Reputation, u.CreationDate
    HAVING COUNT(DISTINCT p.Id) > 0
    ORDER BY COUNT(DISTINCT p.Id) DESC, u.Reputation DESC;
END;
*/

-- =====================================================
-- PROBLEMS ADDRESSED BY THIS REWRITE:
--
-- 1. COUNT(DISTINCT) on both Posts.Id and Comments.Id causes the optimizer
--    to use Eager Spools (reading data 3 times). By pre-aggregating Posts
--    data and then joining to Comments counts, we eliminate the triple-read.
--
-- 2. The (@UserId IS NULL OR u.Id = @UserId) catch-all pattern prevents
--    optimal index usage. Adding OPTION(RECOMPILE) allows the optimizer
--    to evaluate the actual parameter values at runtime and produce an
--    optimal plan for each call.
--
-- 3. LEFT JOIN + HAVING COUNT > 0 is effectively an INNER JOIN on Posts.
--    Changing to INNER JOIN gives the optimizer more freedom.
--
-- 4. AVG(CAST(p.Score as FLOAT)) across the join with Comments inflates
--    the average because of row duplication. Pre-aggregating fixes correctness
--    in addition to performance.
-- =====================================================

ALTER PROCEDURE [dbo].[Demo1_DashboardQuery]
    @UserId INT = NULL,
    @StartDate DATETIME = '2020-01-01',
    @EndDate DATETIME = '2024-12-31'
AS
BEGIN
    SET NOCOUNT ON;

    -- Step 1: Pre-aggregate Posts data per User
    --   This avoids row duplication when joining to Comments
    --   and eliminates the need for COUNT(DISTINCT p.Id)
    ;WITH UserPosts AS (
        SELECT
            p.OwnerUserId,
            COUNT(*) AS QuestionCount,
            AVG(CAST(p.Score AS FLOAT)) AS AvgQuestionScore,
            SUM(CASE WHEN p.AcceptedAnswerId IS NOT NULL THEN 1 ELSE 0 END) AS AcceptedAnswers,
            MAX(p.ViewCount) AS MaxViews
        FROM dbo.Posts p
        WHERE p.PostTypeId = 1
            AND p.CreationDate BETWEEN @StartDate AND @EndDate
        GROUP BY p.OwnerUserId
    ),
    -- Step 2: Count comments per post, then aggregate per user
    --   Pre-aggregating avoids COUNT(DISTINCT c.Id) across the full join
    PostComments AS (
        SELECT
            p.OwnerUserId,
            COUNT(c.Id) AS CommentCount
        FROM dbo.Posts p
        INNER JOIN dbo.Comments c ON p.Id = c.PostId
            AND c.CreationDate BETWEEN @StartDate AND @EndDate
        WHERE p.PostTypeId = 1
            AND p.CreationDate BETWEEN @StartDate AND @EndDate
        GROUP BY p.OwnerUserId
    )
    SELECT TOP 100
        u.DisplayName,
        u.Reputation,
        up.QuestionCount,
        ISNULL(pc.CommentCount, 0) AS CommentCount,
        up.AvgQuestionScore,
        up.AcceptedAnswers,
        up.MaxViews,
        u.CreationDate AS UserJoinDate
    FROM dbo.Users u
    INNER JOIN UserPosts up ON u.Id = up.OwnerUserId
    LEFT JOIN PostComments pc ON u.Id = pc.OwnerUserId
    WHERE u.CreationDate BETWEEN @StartDate AND @EndDate
        AND (@UserId IS NULL OR u.Id = @UserId)
        AND u.Reputation > 100
    ORDER BY up.QuestionCount DESC, u.Reputation DESC
    OPTION (RECOMPILE);
    -- OPTION(RECOMPILE) eliminates the catch-all pattern problem:
    -- When @UserId IS NULL, the optimizer removes that predicate entirely
    -- When @UserId has a value, the optimizer can seek directly on UserId
END;
GO
