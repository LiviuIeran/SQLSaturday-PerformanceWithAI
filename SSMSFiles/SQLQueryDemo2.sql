SELECT 
    p.PostTypeId,
    MONTH(p.CreationDate) AS PostMonth,
    COUNT(*)             AS TotalVotes,
    SUM(v.BountyAmount)  AS TotalBounty,
    AVG(p.Score)         AS AvgScore
FROM dbo.Votes v
    INNER JOIN dbo.Posts p ON p.Id = v.PostId
WHERE v.CreationDate >= '2015-01-01'
  AND v.CreationDate <  '2015-07-01'
GROUP BY p.PostTypeId, MONTH(p.CreationDate)
ORDER BY PostMonth DESC, TotalVotes DESC;