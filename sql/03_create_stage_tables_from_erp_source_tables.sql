-- Crea nello Stage le tabelle corrispondenti alle tabelle dbo della sorgente ERP.
-- Lo script copia la struttura, non i dati; il caricamento è demandato a SSIS.
USE BI_L0_STAGE;
GO

-- Separa gli oggetti Stage dallo schema dbo della sorgente.
IF SCHEMA_ID('stg') IS NULL
    EXEC('CREATE SCHEMA stg');
GO

DECLARE @TABLE_NAME SYSNAME;
DECLARE @COLUMN_LIST NVARCHAR(MAX);
DECLARE @KEY_LIST NVARCHAR(MAX);
DECLARE @SQL NVARCHAR(MAX);

-- Elenca le tabelle sorgente da replicare nello schema stg.
DECLARE TABLES CURSOR LOCAL FAST_FORWARD FOR
    SELECT T.name
    FROM ERP_SOURCE.sys.tables AS T
    INNER JOIN ERP_SOURCE.sys.schemas AS S ON S.schema_id = T.schema_id
    WHERE S.name = 'dbo'
    ORDER BY T.name;

OPEN TABLES;
FETCH NEXT FROM TABLES INTO @TABLE_NAME;

WHILE @@FETCH_STATUS = 0
BEGIN
    IF OBJECT_ID(QUOTENAME('stg') + '.' + QUOTENAME(@TABLE_NAME), 'U') IS NULL
    BEGIN
        -- SELECT INTO crea una tabella vuota; RECID rimane un valore sorgente,
        -- senza ereditare la proprietà IDENTITY della tabella ERP.
        SELECT @COLUMN_LIST = STRING_AGG(
            CONVERT(NVARCHAR(MAX),
                CASE WHEN C.name = 'RECID'
                    THEN N'CONVERT(INT, S.' + QUOTENAME(C.name) + N') AS ' + QUOTENAME(C.name)
                    ELSE N'S.' + QUOTENAME(C.name)
                END), N',') WITHIN GROUP (ORDER BY C.column_id)
        FROM ERP_SOURCE.sys.columns AS C
        INNER JOIN ERP_SOURCE.sys.tables AS T ON T.object_id = C.object_id
        INNER JOIN ERP_SOURCE.sys.schemas AS S ON S.schema_id = T.schema_id
        WHERE S.name = 'dbo' AND T.name = @TABLE_NAME;

        SET @SQL = N'SELECT TOP (0) ' + @COLUMN_LIST
            + N' INTO BI_L0_STAGE.stg.' + QUOTENAME(@TABLE_NAME)
            + N' FROM ERP_SOURCE.dbo.' + QUOTENAME(@TABLE_NAME) + N' AS S;';
        EXEC sys.sp_executesql @SQL;

        -- Ricostruisce la chiave business della sorgente e l'unicità di RECID.
        SELECT @KEY_LIST = STRING_AGG(
            CONVERT(NVARCHAR(MAX), QUOTENAME(C.name)), N',')
            WITHIN GROUP (ORDER BY IC.key_ordinal)
        FROM ERP_SOURCE.sys.indexes AS I
        INNER JOIN ERP_SOURCE.sys.index_columns AS IC
            ON IC.object_id = I.object_id AND IC.index_id = I.index_id
        INNER JOIN ERP_SOURCE.sys.columns AS C
            ON C.object_id = IC.object_id AND C.column_id = IC.column_id
        INNER JOIN ERP_SOURCE.sys.tables AS T ON T.object_id = I.object_id
        INNER JOIN ERP_SOURCE.sys.schemas AS S ON S.schema_id = T.schema_id
        WHERE S.name = 'dbo' AND T.name = @TABLE_NAME AND I.is_primary_key = 1;

        SET @SQL = N'ALTER TABLE BI_L0_STAGE.stg.' + QUOTENAME(@TABLE_NAME)
            + N' ALTER COLUMN RECID INT NOT NULL;'
            + N' ALTER TABLE BI_L0_STAGE.stg.' + QUOTENAME(@TABLE_NAME)
            + N' ADD CONSTRAINT ' + QUOTENAME(N'PK_' + @TABLE_NAME)
            + N' PRIMARY KEY (' + @KEY_LIST + N');'
            + N' CREATE UNIQUE INDEX ' + QUOTENAME(N'UX_' + @TABLE_NAME + N'_RECID')
            + N' ON BI_L0_STAGE.stg.' + QUOTENAME(@TABLE_NAME) + N' (RECID);';
        EXEC sys.sp_executesql @SQL;
    END;

    FETCH NEXT FROM TABLES INTO @TABLE_NAME;
END;

CLOSE TABLES;
DEALLOCATE TABLES;
GO
