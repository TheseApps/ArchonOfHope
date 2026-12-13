-- 0001 core: a minimal relational spine with foreign keys.
-- Replace/extend freely; each numbered file must have a matching down/ file.

EXEC('CREATE SCHEMA ref');  -- ref = reference data, seeded from the repo, never exported

CREATE TABLE ref.Dimension (
    DimensionId TINYINT       NOT NULL PRIMARY KEY,   -- 1..4 (1D..4D)
    Name        NVARCHAR(50)  NOT NULL UNIQUE
);

INSERT ref.Dimension (DimensionId, Name) VALUES
 (1, N'1D self-contained'), (2, N'2D tabular/referential'),
 (3, N'3D notary/oversight'), (4, N'4D subjectivity');

CREATE TABLE dbo.Node (
    NodeId       UNIQUEIDENTIFIER NOT NULL PRIMARY KEY,
    DimensionId  TINYINT          NOT NULL
        CONSTRAINT FK_Node_Dimension REFERENCES ref.Dimension(DimensionId),
    ParentNodeId UNIQUEIDENTIFIER NULL
        CONSTRAINT FK_Node_Parent REFERENCES dbo.Node(NodeId),
    Label        NVARCHAR(200)    NOT NULL,
    CreatedUtc   DATETIME2(3)     NOT NULL DEFAULT SYSUTCDATETIME()
);

CREATE TABLE dbo.Link (
    FromNodeId UNIQUEIDENTIFIER NOT NULL
        CONSTRAINT FK_Link_From REFERENCES dbo.Node(NodeId),
    ToNodeId   UNIQUEIDENTIFIER NOT NULL
        CONSTRAINT FK_Link_To   REFERENCES dbo.Node(NodeId),
    Kind       NVARCHAR(50)     NOT NULL,
    CONSTRAINT PK_Link PRIMARY KEY (FromNodeId, ToNodeId, Kind)
);
