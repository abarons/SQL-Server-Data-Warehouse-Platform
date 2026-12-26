USE ETL_CONTROL;
GO

-- Esegue il caricamento di una singola tabella configurata: legge la SELECT,
-- applica un MERGE sulla Landing e aggiorna watermark ed esito del tentativo.
CREATE OR ALTER PROCEDURE dbo.sp_Run_ETL_Ingestion
    @SOURCE_DATABASE VARCHAR(150),
    @SOURCE_SCHEMA VARCHAR(10),
    @SOURCE_TABLE VARCHAR(150),
    @MASTER_RUN_ID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;

    -- Variabili di configurazione, colonne per il MERGE e dati di audit del run.
    DECLARE
        @TARGET_DATABASE VARCHAR(150),
        @TARGET_SCHEMA VARCHAR(10),
        @TARGET_TABLE VARCHAR(150),
        @PRIMARY_KEY_COLUMNS VARCHAR(500),
        @WATERMARK_COLUMN VARCHAR(150),
        @QUERY VARCHAR(MAX),
        @CURRENT_WATERMARK DATETIME,
        @WATERMARK_FROM DATETIME,
        @WATERMARK_TO DATETIME,
        @STARTED_AT DATETIME = GETUTCDATE(),
        @ENDED_AT DATETIME,
        @TARGET_COLUMNS NVARCHAR(MAX),
        @SOURCE_COLUMNS NVARCHAR(MAX),
        @UPDATE_COLUMNS NVARCHAR(MAX),
        @MATCH_PREDICATE NVARCHAR(MAX),
        @METADATA_SQL NVARCHAR(MAX),
        @MERGE_SQL NVARCHAR(MAX),
        @ROWS_READ BIGINT = 0,
        @ROWS_INSERTED BIGINT = 0,
        @ROWS_UPDATED BIGINT = 0,
        @ERROR_NUMBER INT,
        @ERROR_MESSAGE VARCHAR(4000);

    -- 1. Recupera la configurazione della tabella richiesta da SSIS.
    -- QUERY contiene la SELECT sorgente; PRIMARY_KEY_COLUMNS guida il match.
    SELECT
        @TARGET_DATABASE = TARGET_DATABASE,
        @TARGET_SCHEMA = TARGET_SCHEMA,
        @TARGET_TABLE = TARGET_TABLE,
        @PRIMARY_KEY_COLUMNS = PRIMARY_KEY_COLUMNS,
        @WATERMARK_COLUMN = WATERMARK_COLUMN,
        @QUERY = QUERY,
        @CURRENT_WATERMARK = WATERMARK
    FROM dbo.ETL_INGESTION_CONFIG
    WHERE SOURCE_DATABASE = @SOURCE_DATABASE
      AND SOURCE_SCHEMA = @SOURCE_SCHEMA
      AND SOURCE_TABLE = @SOURCE_TABLE;

    -- Senza una configurazione non è possibile determinare sorgente e destinazione.
    IF @TARGET_DATABASE IS NULL
        THROW 50001, N'Non esiste una configurazione ETL per la tabella sorgente richiesta.', 1;

    -- 2. Rilegge dal giorno precedente al watermark salvato per includere
    -- eventuali modifiche con timestamp uguale o prossimo al confine.
    SET @WATERMARK_FROM =
        CASE WHEN @CURRENT_WATERMARK IS NULL THEN NULL
             ELSE DATEADD(DAY, -1, CONVERT(DATETIME, CONVERT(DATE, @CURRENT_WATERMARK)))
        END;

    -- 3. Registra l'avvio del tentativo e rende visibile lo stato RUNNING.
    INSERT dbo.ETL_INGESTION_LOG
    (
        MASTER_RUN_ID, SOURCE_DATABASE, SOURCE_SCHEMA, SOURCE_TABLE,
        TARGET_DATABASE, TARGET_SCHEMA, TARGET_TABLE, STATUS, STARTED_AT,
        WATERMARK_FROM
    )
    VALUES
    (
        @MASTER_RUN_ID, @SOURCE_DATABASE, @SOURCE_SCHEMA, @SOURCE_TABLE,
        @TARGET_DATABASE, @TARGET_SCHEMA, @TARGET_TABLE, 'RUNNING', @STARTED_AT,
        @WATERMARK_FROM
    );

    UPDATE dbo.ETL_INGESTION_CONFIG
    SET STATUS = 'RUNNING',
        LAST_MASTER_RUN_ID = @MASTER_RUN_ID,
        LAST_STARTED_AT = @STARTED_AT,
        LAST_ERROR_MESSAGE = NULL
    WHERE SOURCE_DATABASE = @SOURCE_DATABASE
      AND SOURCE_SCHEMA = @SOURCE_SCHEMA
      AND SOURCE_TABLE = @SOURCE_TABLE;

    -- 4. Costruisce la condizione di match dalle chiavi, anche composite.
    -- I nomi sono poi quotati prima di essere usati nel SQL dinamico.
    BEGIN TRY
    CREATE TABLE #KEY_COLUMNS (COLUMN_NAME SYSNAME NOT NULL);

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

    -- Legge le colonne della tabella target: tutte entrano nell'INSERT,
    -- mentre nell'UPDATE si escludono le colonne della chiave di business.
    SET @METADATA_SQL = N'
        SELECT
            @TARGET_COLUMNS = STRING_AGG(
                CONVERT(NVARCHAR(MAX), QUOTENAME(C.name)), N'','')
                WITHIN GROUP (ORDER BY C.column_id),
            @SOURCE_COLUMNS = STRING_AGG(
                CONVERT(NVARCHAR(MAX), N''S.'' + QUOTENAME(C.name)), N'','')
                WITHIN GROUP (ORDER BY C.column_id),
            @UPDATE_COLUMNS = STRING_AGG(
                CONVERT(NVARCHAR(MAX),
                    CASE WHEN K.COLUMN_NAME IS NULL
                    THEN N''T.'' + QUOTENAME(C.name)
                        + N'' = S.'' + QUOTENAME(C.name)
                    END), N'','')
                WITHIN GROUP (ORDER BY C.column_id)
        FROM ' + QUOTENAME(@TARGET_DATABASE) + N'.sys.columns AS C
        LEFT JOIN #KEY_COLUMNS AS K
            ON K.COLUMN_NAME = C.name
        INNER JOIN ' + QUOTENAME(@TARGET_DATABASE) + N'.sys.tables AS T
            ON T.object_id = C.object_id
        INNER JOIN ' + QUOTENAME(@TARGET_DATABASE) + N'.sys.schemas AS S
            ON S.schema_id = T.schema_id
        WHERE S.name = @TARGET_SCHEMA
          AND T.name = @TARGET_TABLE
          AND C.is_computed = 0;';

    EXEC sys.sp_executesql
        @METADATA_SQL,
        N'@TARGET_SCHEMA VARCHAR(10),
          @TARGET_TABLE VARCHAR(150),
          @TARGET_COLUMNS NVARCHAR(MAX) OUTPUT,
          @SOURCE_COLUMNS NVARCHAR(MAX) OUTPUT,
          @UPDATE_COLUMNS NVARCHAR(MAX) OUTPUT',
        @TARGET_SCHEMA = @TARGET_SCHEMA,
        @TARGET_TABLE = @TARGET_TABLE,
        @TARGET_COLUMNS = @TARGET_COLUMNS OUTPUT,
        @SOURCE_COLUMNS = @SOURCE_COLUMNS OUTPUT,
        @UPDATE_COLUMNS = @UPDATE_COLUMNS OUTPUT;

    -- Interrompe il run se la chiave o la struttura target non permettono il MERGE.
    IF @MATCH_PREDICATE IS NULL OR @TARGET_COLUMNS IS NULL OR @UPDATE_COLUMNS IS NULL
        THROW 50002, N'La tabella target o la chiave business configurata non è valida.', 1;

    -- L'OUTPUT del MERGE raccoglie le azioni per calcolare i conteggi.
    CREATE TABLE #MERGE_RESULT
    (
        ACTION_NAME NVARCHAR(10) NOT NULL
    );

    SET @MERGE_SQL =
        N'MERGE ' + QUOTENAME(@TARGET_DATABASE) + N'.'
            + QUOTENAME(@TARGET_SCHEMA) + N'.' + QUOTENAME(@TARGET_TABLE) + N' AS T '
        + N'USING (' + CONVERT(NVARCHAR(MAX), @QUERY) + N') AS S '
        + N'ON ' + @MATCH_PREDICATE + N' '
        + N'WHEN MATCHED THEN UPDATE SET ' + @UPDATE_COLUMNS + N' '
        + N'WHEN NOT MATCHED BY TARGET THEN INSERT (' + @TARGET_COLUMNS + N') '
        + N'VALUES (' + @SOURCE_COLUMNS + N') '
        + N'OUTPUT $action INTO #MERGE_RESULT (ACTION_NAME);';

        -- 5. MERGE e aggiornamento di configurazione/log sono atomici:
        -- un errore annulla le modifiche e lascia invariato il watermark.
        BEGIN TRANSACTION;

        EXEC sys.sp_executesql
            @MERGE_SQL,
            N'@WATERMARK_FROM DATETIME',
            @WATERMARK_FROM = @WATERMARK_FROM;

        -- 6. Calcola i conteggi e usa l'ora UTC d'inizio di questa ingestion
        -- come watermark: questo valore non dipende dalle date dei dati sorgente.
        SELECT
            @ROWS_READ = COUNT_BIG(*),
            @ROWS_INSERTED = COUNT_BIG(CASE WHEN ACTION_NAME = 'INSERT' THEN 1 END),
            @ROWS_UPDATED = COUNT_BIG(CASE WHEN ACTION_NAME = 'UPDATE' THEN 1 END)
        FROM #MERGE_RESULT;

        SET @WATERMARK_TO = @STARTED_AT;

        SET @ENDED_AT = GETUTCDATE();

        -- 7. Pubblica lo stato COMPLETED e il nuovo watermark solo dopo il MERGE.
        UPDATE dbo.ETL_INGESTION_CONFIG
        SET WATERMARK = @WATERMARK_TO,
            STATUS = 'COMPLETED',
            LAST_ENDED_AT = @ENDED_AT,
            LAST_SUCCESSFUL_AT = @ENDED_AT
        WHERE SOURCE_DATABASE = @SOURCE_DATABASE
          AND SOURCE_SCHEMA = @SOURCE_SCHEMA
          AND SOURCE_TABLE = @SOURCE_TABLE;

        UPDATE dbo.ETL_INGESTION_LOG
        SET STATUS = 'COMPLETED',
            ENDED_AT = @ENDED_AT,
            WATERMARK_TO = @WATERMARK_TO,
            ROWS_READ = @ROWS_READ,
            ROWS_INSERTED = @ROWS_INSERTED,
            ROWS_UPDATED = @ROWS_UPDATED
        WHERE SOURCE_DATABASE = @SOURCE_DATABASE
          AND SOURCE_SCHEMA = @SOURCE_SCHEMA
          AND SOURCE_TABLE = @SOURCE_TABLE
          AND STARTED_AT = @STARTED_AT;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        -- 8. In caso di errore annulla il MERGE, registra il messaggio e rilancia
        -- l'errore affinché SSIS possa rilevare il fallimento del worker.
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;

        SET @ENDED_AT = GETUTCDATE();
        SET @ERROR_NUMBER = ERROR_NUMBER();
        SET @ERROR_MESSAGE = CONVERT(VARCHAR(4000), ERROR_MESSAGE());

        UPDATE dbo.ETL_INGESTION_CONFIG
        SET STATUS = 'FAILED',
            LAST_ENDED_AT = @ENDED_AT,
            LAST_ERROR_MESSAGE = @ERROR_MESSAGE
        WHERE SOURCE_DATABASE = @SOURCE_DATABASE
          AND SOURCE_SCHEMA = @SOURCE_SCHEMA
          AND SOURCE_TABLE = @SOURCE_TABLE;

        UPDATE dbo.ETL_INGESTION_LOG
        SET STATUS = 'FAILED',
            ENDED_AT = @ENDED_AT,
            ERROR_NUMBER = @ERROR_NUMBER,
            ERROR_MESSAGE = @ERROR_MESSAGE
        WHERE SOURCE_DATABASE = @SOURCE_DATABASE
          AND SOURCE_SCHEMA = @SOURCE_SCHEMA
          AND SOURCE_TABLE = @SOURCE_TABLE
          AND STARTED_AT = @STARTED_AT;

        THROW;
    END CATCH;
END;
GO
