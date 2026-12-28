-- Installa il worker per le configurazioni DWH richiamate dal pacchetto SSIS.
USE BI_CONTROL;
GO

-- Carica una vista Landing nella tabella DWH configurata.
-- Le dimensioni sono lette interamente; i fatti usano il watermark.
CREATE OR ALTER PROCEDURE dbo.sp_Run_ETL_DWH
    @SOURCE_DATABASE VARCHAR(150),
    @SOURCE_SCHEMA VARCHAR(10),
    @SOURCE_TABLE VARCHAR(150),
    @SSIS_RUN_ID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE
        @TARGET_DATABASE VARCHAR(150),
        @TARGET_SCHEMA VARCHAR(10),
        @TARGET_TABLE VARCHAR(150),
        @CONFIG_RECID INT,
        @LOAD_TYPE VARCHAR(20),
        @PRIMARY_KEY_COLUMNS VARCHAR(500),
        @QUERY VARCHAR(MAX),
        @CURRENT_WATERMARK DATETIME,
        @WATERMARK_FROM DATETIME,
        @WATERMARK_TO DATETIME,
        @STARTED_AT DATETIME,
        @ENDED_AT DATETIME,
        @LOG_RECID INT,
        @LOCK_RESOURCE NVARCHAR(255),
        @LOCK_RESULT INT,
        @TARGET_COLUMNS NVARCHAR(MAX),
        @SOURCE_COLUMNS NVARCHAR(MAX),
        @UPDATE_COLUMNS NVARCHAR(MAX),
        @MATCH_PREDICATE NVARCHAR(MAX),
        @METADATA_SQL NVARCHAR(MAX),
        @MERGE_SQL NVARCHAR(MAX),
        @MISSING_KEYS INT,
        @ROWS_READ BIGINT = 0,
        @ROWS_INSERTED BIGINT = 0,
        @ROWS_UPDATED BIGINT = 0,
        @ERROR_NUMBER INT,
        @ERROR_MESSAGE VARCHAR(4000);

    -- 1. Legge la configurazione richiesta dal pacchetto SSIS.
    SELECT
        @CONFIG_RECID = RECID,
        @TARGET_DATABASE = TARGET_DATABASE,
        @TARGET_SCHEMA = TARGET_SCHEMA,
        @TARGET_TABLE = TARGET_TABLE,
        @LOAD_TYPE = LOAD_TYPE,
        @PRIMARY_KEY_COLUMNS = PRIMARY_KEY_COLUMNS,
        @QUERY = QUERY
    FROM dbo.ETL_DWH_CONFIG
    WHERE SOURCE_DATABASE = @SOURCE_DATABASE
      AND SOURCE_SCHEMA = @SOURCE_SCHEMA
      AND SOURCE_TABLE = @SOURCE_TABLE
      AND IS_ENABLED = 1;

    IF @TARGET_DATABASE IS NULL
        THROW 50100, N'La configurazione DWH richiesta non esiste o non è abilitata.', 1;

    -- 2. Evita che due sessioni carichino contemporaneamente la stessa tabella.
    -- Il lock appartiene alla sessione e viene rilasciato sia in successo sia in errore.
    SET @LOCK_RESOURCE = CONCAT(N'ETL_DWH:', @CONFIG_RECID);
    EXEC @LOCK_RESULT = sys.sp_getapplock
        @Resource = @LOCK_RESOURCE, @LockMode = 'Exclusive',
        @LockOwner = 'Session', @LockTimeout = 0;
    IF @LOCK_RESULT < 0
    BEGIN
        SET @STARTED_AT = GETUTCDATE();
        INSERT dbo.ETL_DWH_LOG
        (
            SSIS_RUN_ID, SOURCE_DATABASE, SOURCE_SCHEMA, SOURCE_TABLE,
            TARGET_DATABASE, TARGET_SCHEMA, TARGET_TABLE, STATUS, STARTED_AT, ENDED_AT,
            ERROR_NUMBER, ERROR_MESSAGE
        )
        VALUES
        (
            @SSIS_RUN_ID, @SOURCE_DATABASE, @SOURCE_SCHEMA, @SOURCE_TABLE,
            @TARGET_DATABASE, @TARGET_SCHEMA, @TARGET_TABLE, 'FAILED', @STARTED_AT, @STARTED_AT,
            50101, 'Il caricamento DWH è già in esecuzione o non è possibile acquisire il lock.'
        );
        THROW 50101, N'Il caricamento DWH è già in esecuzione o non è possibile acquisire il lock.', 1;
    END;

    BEGIN TRY
        -- 3. Legge il watermark solo dopo il lock: un caricamento precedente potrebbe averlo aggiornato.
        SELECT @CURRENT_WATERMARK = WATERMARK
        FROM dbo.ETL_DWH_CONFIG
        WHERE RECID = @CONFIG_RECID;

        SET @STARTED_AT = GETUTCDATE();
        -- Come per la Landing, l'incrementale rilegge dal giorno precedente.
        -- Per FULL e primo caricamento il watermark di partenza rimane NULL.
        SET @WATERMARK_FROM =
            CASE WHEN @LOAD_TYPE = 'INCREMENTAL' AND @CURRENT_WATERMARK IS NOT NULL
                 THEN DATEADD(DAY, -1, CONVERT(DATETIME, CONVERT(DATE, @CURRENT_WATERMARK)))
                 ELSE NULL
            END;

        -- 4. Registra l'avvio prima della transazione, così il tentativo resta visibile anche in caso di errore.
        INSERT dbo.ETL_DWH_LOG
        (
            SSIS_RUN_ID, SOURCE_DATABASE, SOURCE_SCHEMA, SOURCE_TABLE,
            TARGET_DATABASE, TARGET_SCHEMA, TARGET_TABLE, STATUS, STARTED_AT, WATERMARK_FROM
        )
        VALUES
        (
            @SSIS_RUN_ID, @SOURCE_DATABASE, @SOURCE_SCHEMA, @SOURCE_TABLE,
            @TARGET_DATABASE, @TARGET_SCHEMA, @TARGET_TABLE, 'RUNNING', @STARTED_AT, @WATERMARK_FROM
        );
        SET @LOG_RECID = SCOPE_IDENTITY();

        UPDATE dbo.ETL_DWH_CONFIG
        SET STATUS = 'RUNNING', LAST_SSIS_RUN_ID = @SSIS_RUN_ID,
            LAST_STARTED_AT = @STARTED_AT, LAST_ERROR_MESSAGE = NULL
        WHERE RECID = @CONFIG_RECID;

        -- 5. Prepara la condizione di MERGE dalle chiavi configurate, anche composte.
        CREATE TABLE #KEY_COLUMNS (COLUMN_NAME SYSNAME NOT NULL PRIMARY KEY);
        INSERT #KEY_COLUMNS (COLUMN_NAME)
        SELECT TRIM(value)
        FROM STRING_SPLIT(@PRIMARY_KEY_COLUMNS, '|')
        WHERE TRIM(value) <> '';

        SELECT @MATCH_PREDICATE = STRING_AGG
        (
            CONVERT(NVARCHAR(MAX), N'T.' + QUOTENAME(COLUMN_NAME)
                + N' = S.' + QUOTENAME(COLUMN_NAME)),
            N' AND '
        )
        FROM #KEY_COLUMNS;

        -- Legge le colonne della destinazione: le chiavi non vengono aggiornate.
        -- Nella stessa lettura verifica che tutte le chiavi configurate esistano.
        SET @METADATA_SQL = N'
            SELECT
                @TARGET_COLUMNS = STRING_AGG(CONVERT(NVARCHAR(MAX), QUOTENAME(C.name)), N'','')
                    WITHIN GROUP (ORDER BY C.column_id),
                @SOURCE_COLUMNS = STRING_AGG(CONVERT(NVARCHAR(MAX), N''S.'' + QUOTENAME(C.name)), N'','')
                    WITHIN GROUP (ORDER BY C.column_id),
                @UPDATE_COLUMNS = STRING_AGG(CONVERT(NVARCHAR(MAX),
                    CASE WHEN K.COLUMN_NAME IS NULL
                    THEN N''T.'' + QUOTENAME(C.name) + N'' = S.'' + QUOTENAME(C.name)
                    END), N'','')
                    WITHIN GROUP (ORDER BY C.column_id),
                @MISSING_KEYS = (SELECT COUNT(*) FROM #KEY_COLUMNS) - COUNT(K.COLUMN_NAME)
            FROM ' + QUOTENAME(@TARGET_DATABASE) + N'.sys.columns AS C
            INNER JOIN ' + QUOTENAME(@TARGET_DATABASE) + N'.sys.tables AS T ON T.object_id = C.object_id
            INNER JOIN ' + QUOTENAME(@TARGET_DATABASE) + N'.sys.schemas AS S ON S.schema_id = T.schema_id
            LEFT JOIN #KEY_COLUMNS AS K ON K.COLUMN_NAME = C.name
            WHERE S.name = @TARGET_SCHEMA AND T.name = @TARGET_TABLE AND C.is_computed = 0;';

        EXEC sys.sp_executesql @METADATA_SQL,
            N'@TARGET_SCHEMA VARCHAR(10), @TARGET_TABLE VARCHAR(150),
              @TARGET_COLUMNS NVARCHAR(MAX) OUTPUT, @SOURCE_COLUMNS NVARCHAR(MAX) OUTPUT,
              @UPDATE_COLUMNS NVARCHAR(MAX) OUTPUT, @MISSING_KEYS INT OUTPUT',
            @TARGET_SCHEMA = @TARGET_SCHEMA, @TARGET_TABLE = @TARGET_TABLE,
            @TARGET_COLUMNS = @TARGET_COLUMNS OUTPUT, @SOURCE_COLUMNS = @SOURCE_COLUMNS OUTPUT,
            @UPDATE_COLUMNS = @UPDATE_COLUMNS OUTPUT, @MISSING_KEYS = @MISSING_KEYS OUTPUT;

        IF @MATCH_PREDICATE IS NULL OR @TARGET_COLUMNS IS NULL
           OR @UPDATE_COLUMNS IS NULL OR @MISSING_KEYS <> 0
            THROW 50102, N'La tabella target o la chiave business configurata non è valida.', 1;

        -- 6. Il MERGE inserisce le nuove righe e aggiorna quelle esistenti;
        -- le righe assenti dalla sorgente non vengono cancellate.
        CREATE TABLE #MERGE_RESULT (ACTION_NAME NVARCHAR(10) NOT NULL);
        SET @MERGE_SQL =
            N'MERGE ' + QUOTENAME(@TARGET_DATABASE) + N'.'
                + QUOTENAME(@TARGET_SCHEMA) + N'.' + QUOTENAME(@TARGET_TABLE) + N' AS T '
            + N'USING (' + CONVERT(NVARCHAR(MAX), @QUERY) + N') AS S '
            + N'ON ' + @MATCH_PREDICATE + N' '
            + N'WHEN MATCHED THEN UPDATE SET ' + @UPDATE_COLUMNS + N' '
            + N'WHEN NOT MATCHED BY TARGET THEN INSERT (' + @TARGET_COLUMNS + N') '
            + N'VALUES (' + @SOURCE_COLUMNS + N') '
            + N'OUTPUT $action INTO #MERGE_RESULT (ACTION_NAME);';

        -- 7. Dati, watermark ed esito positivo vengono confermati insieme.
        BEGIN TRANSACTION;
        EXEC sys.sp_executesql @MERGE_SQL, N'@WATERMARK_FROM DATETIME',
            @WATERMARK_FROM = @WATERMARK_FROM;

        -- L'OUTPUT del MERGE permette di registrare righe lette, inserite e aggiornate.
        SELECT
            @ROWS_READ = COUNT_BIG(*),
            @ROWS_INSERTED = COUNT_BIG(CASE WHEN ACTION_NAME = 'INSERT' THEN 1 END),
            @ROWS_UPDATED = COUNT_BIG(CASE WHEN ACTION_NAME = 'UPDATE' THEN 1 END)
        FROM #MERGE_RESULT;

        -- Il nuovo watermark è l'ora UTC di inizio; i caricamenti FULL non ne hanno uno.
        SET @WATERMARK_TO = CASE WHEN @LOAD_TYPE = 'INCREMENTAL' THEN @STARTED_AT ELSE NULL END;
        SET @ENDED_AT = GETUTCDATE();

        UPDATE dbo.ETL_DWH_CONFIG
        SET WATERMARK = @WATERMARK_TO, STATUS = 'COMPLETED',
            LAST_ENDED_AT = @ENDED_AT, LAST_SUCCESSFUL_AT = @ENDED_AT
        WHERE RECID = @CONFIG_RECID;

        UPDATE dbo.ETL_DWH_LOG
        SET STATUS = 'COMPLETED', ENDED_AT = @ENDED_AT, WATERMARK_TO = @WATERMARK_TO,
            ROWS_READ = @ROWS_READ, ROWS_INSERTED = @ROWS_INSERTED, ROWS_UPDATED = @ROWS_UPDATED
        WHERE RECID = @LOG_RECID;
        COMMIT TRANSACTION;

        EXEC sys.sp_releaseapplock @Resource = @LOCK_RESOURCE, @LockOwner = 'Session';
    END TRY
    BEGIN CATCH
        -- 8. Annulla il caricamento, registra l'errore e lo rilancia a SSIS.
        -- Il watermark precedente rimane invariato dopo il rollback.
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;

        SELECT @ENDED_AT = GETUTCDATE(), @ERROR_NUMBER = ERROR_NUMBER(),
               @ERROR_MESSAGE = CONVERT(VARCHAR(4000), ERROR_MESSAGE());

        IF @LOG_RECID IS NOT NULL
        BEGIN
            UPDATE dbo.ETL_DWH_CONFIG
            SET STATUS = 'FAILED', LAST_ENDED_AT = @ENDED_AT, LAST_ERROR_MESSAGE = @ERROR_MESSAGE
            WHERE RECID = @CONFIG_RECID;

            UPDATE dbo.ETL_DWH_LOG
            SET STATUS = 'FAILED', ENDED_AT = @ENDED_AT,
                ERROR_NUMBER = @ERROR_NUMBER, ERROR_MESSAGE = @ERROR_MESSAGE
            WHERE RECID = @LOG_RECID;
        END;

        EXEC sys.sp_releaseapplock @Resource = @LOCK_RESOURCE, @LockOwner = 'Session';
        THROW;
    END CATCH;
END;
GO
