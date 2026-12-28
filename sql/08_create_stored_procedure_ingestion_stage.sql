-- Installa il worker per le configurazioni Stage richiamate dal pacchetto SSIS.
USE BI_CONTROL;
GO

-- Esegue il caricamento di una singola tabella configurata: legge la SELECT,
-- applica un MERGE sulla Landing e aggiorna watermark ed esito del tentativo.
CREATE OR ALTER PROCEDURE dbo.sp_Run_ETL_Stage
    @SOURCE_DATABASE VARCHAR(150),
    @SOURCE_SCHEMA VARCHAR(10),
    @SOURCE_TABLE VARCHAR(150),
    @SSIS_RUN_ID UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;

    -- Variabili di configurazione, colonne per il MERGE e dati di audit del run.
    DECLARE
        @TARGET_DATABASE VARCHAR(150),
        @TARGET_SCHEMA VARCHAR(10),
        @TARGET_TABLE VARCHAR(150),
        @CONFIG_RECID INT,
        @PRIMARY_KEY_COLUMNS VARCHAR(500),
        @WATERMARK_COLUMN VARCHAR(150),
        @QUERY VARCHAR(MAX),
        @CURRENT_WATERMARK DATETIME,
        @WATERMARK_FROM DATETIME,
        @WATERMARK_TO DATETIME,
        @STARTED_AT DATETIME,
        @ENDED_AT DATETIME,
        @LOG_STARTED_AT DATETIME,
        @LOG_RECID INT,
        @LOCK_RESOURCE NVARCHAR(255),
        @LOCK_RESULT INT,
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
        @CONFIG_RECID = RECID,
        @TARGET_DATABASE = TARGET_DATABASE,
        @TARGET_SCHEMA = TARGET_SCHEMA,
        @TARGET_TABLE = TARGET_TABLE,
        @PRIMARY_KEY_COLUMNS = PRIMARY_KEY_COLUMNS,
        @WATERMARK_COLUMN = WATERMARK_COLUMN,
        @QUERY = QUERY
    FROM dbo.ETL_STAGE_CONFIG
    WHERE SOURCE_DATABASE = @SOURCE_DATABASE
      AND SOURCE_SCHEMA = @SOURCE_SCHEMA
      AND SOURCE_TABLE = @SOURCE_TABLE;

    -- Senza una configurazione non è possibile determinare sorgente e destinazione.
    IF @TARGET_DATABASE IS NULL
        THROW 50001, N'Non esiste una configurazione ETL per la tabella sorgente richiesta.', 1;

    -- 2. Il lock di sessione identifica la configurazione, non l'intera procedura:
    -- configurazioni diverse possono essere elaborate contemporaneamente.
    SET @LOCK_RESOURCE = CONCAT(N'ETL_STAGE:', @CONFIG_RECID);
    EXEC @LOCK_RESULT = sys.sp_getapplock
        @Resource = @LOCK_RESOURCE, @LockMode = 'Exclusive',
        @LockOwner = 'Session', @LockTimeout = 0;

    BEGIN TRY
    SET @STARTED_AT = GETUTCDATE();

    -- 3. Solo chi ha acquisito il lock legge il watermark aggiornato.
    IF @LOCK_RESULT >= 0
    BEGIN
        SELECT @CURRENT_WATERMARK = WATERMARK
        FROM dbo.ETL_STAGE_CONFIG
        WHERE RECID = @CONFIG_RECID;

        -- Rilegge dal giorno precedente per includere le modifiche vicine al confine.
        SET @WATERMARK_FROM =
            CASE WHEN @CURRENT_WATERMARK IS NULL THEN NULL
                 ELSE DATEADD(DAY, -1, CONVERT(DATETIME, CONVERT(DATE, @CURRENT_WATERMARK)))
            END;
    END;

    -- 4. Registra anche i tentativi respinti dal lock, senza modificare lo stato
    -- della configurazione che potrebbe essere ancora elaborata da un'altra sessione.
    -- STARTED_AT fa parte della chiave del log e DATETIME ha precisione limitata:
    -- la breve transazione assegna un valore univoco anche ai tentativi simultanei.
    BEGIN TRANSACTION;
    SELECT @LOG_STARTED_AT = MAX(STARTED_AT)
    FROM dbo.ETL_STAGE_LOG WITH (UPDLOCK, HOLDLOCK)
    WHERE SOURCE_DATABASE = @SOURCE_DATABASE
      AND SOURCE_SCHEMA = @SOURCE_SCHEMA
      AND SOURCE_TABLE = @SOURCE_TABLE;

    SET @LOG_STARTED_AT =
        CASE WHEN @LOG_STARTED_AT >= @STARTED_AT THEN DATEADD(MILLISECOND, 3, @LOG_STARTED_AT)
             ELSE @STARTED_AT
        END;

    INSERT dbo.ETL_STAGE_LOG
    (
        SSIS_RUN_ID, SOURCE_DATABASE, SOURCE_SCHEMA, SOURCE_TABLE,
        TARGET_DATABASE, TARGET_SCHEMA, TARGET_TABLE, STATUS, STARTED_AT,
        ENDED_AT, WATERMARK_FROM, ERROR_NUMBER, ERROR_MESSAGE
    )
    VALUES
    (
        @SSIS_RUN_ID, @SOURCE_DATABASE, @SOURCE_SCHEMA, @SOURCE_TABLE,
        @TARGET_DATABASE, @TARGET_SCHEMA, @TARGET_TABLE,
        CASE WHEN @LOCK_RESULT < 0 THEN 'FAILED' ELSE 'RUNNING' END,
        @LOG_STARTED_AT, CASE WHEN @LOCK_RESULT < 0 THEN @LOG_STARTED_AT ELSE NULL END,
        @WATERMARK_FROM, CASE WHEN @LOCK_RESULT < 0 THEN 50003 ELSE NULL END,
        CASE WHEN @LOCK_RESULT < 0
             THEN 'Il caricamento Landing è già in esecuzione o non è possibile acquisire il lock.'
             ELSE NULL END
    );
    SET @LOG_RECID = SCOPE_IDENTITY();
    COMMIT TRANSACTION;

    -- Il lock non viene atteso: dopo la scrittura del log si segnala l'errore a SSIS.
    IF @LOCK_RESULT < 0
        THROW 50003, N'Il caricamento Landing è già in esecuzione o non è possibile acquisire il lock.', 1;

    UPDATE dbo.ETL_STAGE_CONFIG
    SET STATUS = 'RUNNING',
        LAST_SSIS_RUN_ID = @SSIS_RUN_ID,
        LAST_STARTED_AT = @STARTED_AT,
        LAST_ERROR_MESSAGE = NULL
    WHERE RECID = @CONFIG_RECID;

    -- 5. Costruisce la condizione di match dalle chiavi, anche composite.
    -- I nomi sono poi quotati prima di essere usati nel SQL dinamico.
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

        -- 6. MERGE e aggiornamento di configurazione/log sono atomici:
        -- un errore annulla le modifiche e lascia invariato il watermark.
        BEGIN TRANSACTION;

        EXEC sys.sp_executesql
            @MERGE_SQL,
            N'@WATERMARK_FROM DATETIME',
            @WATERMARK_FROM = @WATERMARK_FROM;

        -- 7. Calcola i conteggi e usa l'ora UTC d'inizio di questa ingestion
        -- come watermark: questo valore non dipende dalle date dei dati sorgente.
        SELECT
            @ROWS_READ = COUNT_BIG(*),
            @ROWS_INSERTED = COUNT_BIG(CASE WHEN ACTION_NAME = 'INSERT' THEN 1 END),
            @ROWS_UPDATED = COUNT_BIG(CASE WHEN ACTION_NAME = 'UPDATE' THEN 1 END)
        FROM #MERGE_RESULT;

        SET @WATERMARK_TO = @STARTED_AT;

        SET @ENDED_AT = GETUTCDATE();

        -- 8. Pubblica lo stato COMPLETED e il nuovo watermark solo dopo il MERGE.
        UPDATE dbo.ETL_STAGE_CONFIG
        SET WATERMARK = @WATERMARK_TO,
            STATUS = 'COMPLETED',
            LAST_ENDED_AT = @ENDED_AT,
            LAST_SUCCESSFUL_AT = @ENDED_AT
        WHERE SOURCE_DATABASE = @SOURCE_DATABASE
          AND SOURCE_SCHEMA = @SOURCE_SCHEMA
          AND SOURCE_TABLE = @SOURCE_TABLE;

        UPDATE dbo.ETL_STAGE_LOG
        SET STATUS = 'COMPLETED',
            ENDED_AT = CASE WHEN @ENDED_AT < @LOG_STARTED_AT THEN @LOG_STARTED_AT ELSE @ENDED_AT END,
            WATERMARK_TO = @WATERMARK_TO,
            ROWS_READ = @ROWS_READ,
            ROWS_INSERTED = @ROWS_INSERTED,
            ROWS_UPDATED = @ROWS_UPDATED
        WHERE RECID = @LOG_RECID;

        COMMIT TRANSACTION;

        -- Il lock di sessione si rilascia esplicitamente dopo il caricamento.
        EXEC sys.sp_releaseapplock @Resource = @LOCK_RESOURCE, @LockOwner = 'Session';
    END TRY
    BEGIN CATCH
        -- 9. In caso di errore annulla il MERGE e lascia invariato il watermark.
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;

        -- Un tentativo senza lock è già stato registrato e non deve cambiare
        -- lo stato del caricamento che detiene il lock.
        IF @LOCK_RESULT >= 0
        BEGIN
            SET @ENDED_AT = GETUTCDATE();
            SET @ERROR_NUMBER = ERROR_NUMBER();
            SET @ERROR_MESSAGE = CONVERT(VARCHAR(4000), ERROR_MESSAGE());

            -- Se anche la registrazione dell'errore fallisce, il lock va comunque rilasciato.
            BEGIN TRY
                IF @LOG_RECID IS NOT NULL
                BEGIN
                    UPDATE dbo.ETL_STAGE_CONFIG
                    SET STATUS = 'FAILED',
                        LAST_ENDED_AT = @ENDED_AT,
                        LAST_ERROR_MESSAGE = @ERROR_MESSAGE
                    WHERE RECID = @CONFIG_RECID;

                    UPDATE dbo.ETL_STAGE_LOG
                    SET STATUS = 'FAILED',
                        ENDED_AT = CASE WHEN @ENDED_AT < @LOG_STARTED_AT THEN @LOG_STARTED_AT ELSE @ENDED_AT END,
                        ERROR_NUMBER = @ERROR_NUMBER,
                        ERROR_MESSAGE = @ERROR_MESSAGE
                    WHERE RECID = @LOG_RECID;
                END;
            END TRY
            BEGIN CATCH
                EXEC sys.sp_releaseapplock @Resource = @LOCK_RESOURCE, @LockOwner = 'Session';
                THROW;
            END CATCH;

            -- Rilascia il lock prima di rilanciare l'errore al chiamante SSIS.
            EXEC sys.sp_releaseapplock @Resource = @LOCK_RESOURCE, @LockOwner = 'Session';
        END;

        THROW;
    END CATCH;
END;
GO
