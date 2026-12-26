USE master;
GO

-- Questo script documenta in italiano gli oggetti creati dagli script 00-08.
-- Le descrizioni sono registrate come MS_Description e possono essere aggiornate
-- rieseguendo lo script dopo una modifica del modello.

-- 1. Dizionario delle tabelle applicative e di controllo.
CREATE TABLE #TABLE_DESCRIPTIONS
(
    DATABASE_SCOPE VARCHAR(10) NOT NULL,
    TABLE_NAME SYSNAME NOT NULL,
    DESCRIPTION NVARCHAR(1000) NOT NULL,
    PRIMARY KEY (DATABASE_SCOPE, TABLE_NAME)
);

INSERT #TABLE_DESCRIPTIONS (DATABASE_SCOPE, TABLE_NAME, DESCRIPTION)
VALUES
    ('ERP', 'VENDOR', N'Anagrafica dei fornitori che riforniscono i magazzini.'),
    ('ERP', 'CUSTOMER', N'Anagrafica dei clienti retail.'),
    ('ERP', 'PRODUCT', N'Catalogo dei prodotti commercializzati.'),
    ('ERP', 'STORE', N'Anagrafica dei punti vendita.'),
    ('ERP', 'WAREHOUSE', N'Anagrafica dei magazzini associati ai punti vendita.'),
    ('ERP', 'PURCHASE_ORDER_HEADER', N'Testate degli ordini di acquisto inviati ai fornitori.'),
    ('ERP', 'PURCHASE_ORDER_LINE', N'Righe prodotto degli ordini di acquisto.'),
    ('ERP', 'PURCHASE_LOAD_HEADER', N'Testate delle bolle di carico della merce acquistata.'),
    ('ERP', 'PURCHASE_LOAD_LINE', N'Righe di prodotto e quantità ricevute con le bolle di carico.'),
    ('ERP', 'PURCHASE_INVOICE_HEADER', N'Testate delle fatture passive associate alle bolle di carico.'),
    ('ERP', 'PURCHASE_INVOICE_LINE', N'Righe economiche delle fatture passive.'),
    ('ERP', 'SALES_ORDER_HEADER', N'Testate degli ordini di vendita dei clienti.'),
    ('ERP', 'SALES_ORDER_LINE', N'Righe prodotto degli ordini di vendita.'),
    ('ERP', 'SALES_SHIPMENT_HEADER', N'Testate delle bolle di spedizione ai clienti.'),
    ('ERP', 'SALES_SHIPMENT_LINE', N'Righe di prodotto e quantità spedite ai clienti.'),
    ('ERP', 'SALES_INVOICE_HEADER', N'Testate delle fatture attive associate alle spedizioni.'),
    ('ERP', 'SALES_INVOICE_LINE', N'Righe economiche delle fatture attive.'),
    ('ERP', 'PRODUCT_LEDGER_ENTRY', N'Movimenti di carico e scarico delle giacenze per prodotto e magazzino.'),
    ('CONTROL', 'ETL_INGESTION_CONFIG', N'Configurazione delle tabelle sorgente, destinazioni, chiavi e watermark dell''ingestion.'),
    ('CONTROL', 'ETL_INGESTION_LOG', N'Esito, tempi, watermark, conteggi ed errori dei singoli tentativi SSIS.');

-- Descrizioni delle viste di integrazione presenti nel database Landing.
CREATE TABLE #VIEW_DESCRIPTIONS
(
    VIEW_NAME SYSNAME NOT NULL PRIMARY KEY,
    DESCRIPTION NVARCHAR(1000) NOT NULL
);

INSERT #VIEW_DESCRIPTIONS (VIEW_NAME, DESCRIPTION)
VALUES
    ('vwDimProduct', N'Vista della dimensione prodotto con chiave business, attributi descrittivi e indicatori di stato.'),
    ('vwDimClient', N'Vista della dimensione cliente con chiave business, attributi descrittivi e indicatori di stato.'),
    ('vwFactSalesInvoice', N'Vista a grana riga fattura con chiavi business, misure di riga e timestamp delle sorgenti che la compongono.');

CREATE TABLE #VIEW_COLUMN_DESCRIPTIONS
(
    VIEW_NAME SYSNAME NOT NULL,
    COLUMN_NAME SYSNAME NOT NULL,
    DESCRIPTION NVARCHAR(1000) NOT NULL,
    PRIMARY KEY (VIEW_NAME, COLUMN_NAME)
);

INSERT #VIEW_COLUMN_DESCRIPTIONS (VIEW_NAME, COLUMN_NAME, DESCRIPTION)
VALUES
    ('vwDimProduct', 'ProductKey', N'Chiave business della dimensione prodotto; corrisponde al codice prodotto della sorgente.'),
    ('vwDimProduct', 'ProductCode', N'Codice business del prodotto, esposto anche come ProductKey.'),
    ('vwDimProduct', 'ProductDescription', N'Descrizione commerciale del prodotto.'),
    ('vwDimProduct', 'BrandDescription', N'Descrizione della marca del prodotto, se disponibile.'),
    ('vwDimProduct', 'UnitOfMeasureCode', N'Codice dell''unità di misura del prodotto.'),
    ('vwDimProduct', 'IsActive', N'Indica se il prodotto è attivo nell''operatività corrente.'),
    ('vwDimProduct', 'CreatedAt', N'Data e ora di creazione del prodotto nella sorgente.'),
    ('vwDimProduct', 'ModifiedAt', N'Data e ora UTC dell''ultima modifica del prodotto nella sorgente.'),
    ('vwDimProduct', 'IsDeleted', N'Indica se il prodotto è stato cancellato logicamente nella sorgente.'),
    ('vwDimProduct', 'DeletedAt', N'Data e ora della cancellazione logica del prodotto, se presente.'),
    ('vwDimClient', 'ClientKey', N'Chiave business della dimensione cliente; corrisponde al codice cliente della sorgente.'),
    ('vwDimClient', 'CustomerCode', N'Codice business del cliente, esposto anche come ClientKey.'),
    ('vwDimClient', 'CustomerDescription', N'Denominazione o descrizione del cliente.'),
    ('vwDimClient', 'CustomerType', N'Classificazione del cliente.'),
    ('vwDimClient', 'CountryCode', N'Codice del Paese associato al cliente.'),
    ('vwDimClient', 'CityDescription', N'Nome della città associata al cliente.'),
    ('vwDimClient', 'IsActive', N'Indica se il cliente è attivo nell''operatività corrente.'),
    ('vwDimClient', 'CreatedAt', N'Data e ora di creazione del cliente nella sorgente.'),
    ('vwDimClient', 'ModifiedAt', N'Data e ora UTC dell''ultima modifica del cliente nella sorgente.'),
    ('vwDimClient', 'IsDeleted', N'Indica se il cliente è stato cancellato logicamente nella sorgente.'),
    ('vwDimClient', 'DeletedAt', N'Data e ora della cancellazione logica del cliente, se presente.'),
    ('vwFactSalesInvoice', 'SalesInvoiceNumber', N'Numero business della fattura attiva; prima parte della chiave business della riga.'),
    ('vwFactSalesInvoice', 'SalesInvoiceLineNumber', N'Numero della riga nella fattura; seconda parte della chiave business composta.'),
    ('vwFactSalesInvoice', 'ClientKey', N'Codice business del cliente riportato nella testata della fattura.'),
    ('vwFactSalesInvoice', 'ProductKey', N'Codice business del prodotto riportato nella riga fattura.'),
    ('vwFactSalesInvoice', 'SalesShipmentNumber', N'Numero business della bolla di spedizione collegata alla riga.'),
    ('vwFactSalesInvoice', 'SalesShipmentLineNumber', N'Numero della riga della bolla di spedizione collegata.'),
    ('vwFactSalesInvoice', 'InvoiceDate', N'Data della fattura attiva.'),
    ('vwFactSalesInvoice', 'StoreCode', N'Codice business del punto vendita riportato nella testata.'),
    ('vwFactSalesInvoice', 'CurrencyCode', N'Codice della valuta degli importi della fattura.'),
    ('vwFactSalesInvoice', 'DocumentStatus', N'Stato operativo della fattura nella sorgente.'),
    ('vwFactSalesInvoice', 'InvoicedQuantity', N'Quantità fatturata nella riga.'),
    ('vwFactSalesInvoice', 'UnitOfMeasureCode', N'Codice dell''unità di misura della quantità fatturata.'),
    ('vwFactSalesInvoice', 'UnitPrice', N'Prezzo unitario applicato nella riga.'),
    ('vwFactSalesInvoice', 'DiscountPercent', N'Percentuale di sconto applicata alla riga.'),
    ('vwFactSalesInvoice', 'NetLineAmount', N'Importo netto della riga fattura.'),
    ('vwFactSalesInvoice', 'TaxRatePercent', N'Percentuale dell''aliquota fiscale applicata alla riga.'),
    ('vwFactSalesInvoice', 'TaxAmount', N'Importo delle imposte calcolato per la riga.'),
    ('vwFactSalesInvoice', 'GrossLineAmount', N'Importo lordo della riga, imposte incluse.'),
    ('vwFactSalesInvoice', 'SourceModifiedAt', N'Data e ora UTC più recente tra le modifiche della testata e della riga fattura; supporta l''estrazione incrementale.'),
    ('vwFactSalesInvoice', 'IsDeleted', N'Indica se la riga o la relativa testata è stata cancellata logicamente nella sorgente.'),
    ('vwFactSalesInvoice', 'IsInvoiceHeaderMissing', N'Indica che la riga fattura non trova la relativa testata; consente di rilevare dati orfani.');

-- 2. Dizionario dei nomi colonna condiviso da ERP, Landing e Control.
CREATE TABLE #COLUMN_DESCRIPTIONS
(
    COLUMN_NAME SYSNAME NOT NULL PRIMARY KEY,
    DESCRIPTION NVARCHAR(1000) NOT NULL
);

INSERT #COLUMN_DESCRIPTIONS (COLUMN_NAME, DESCRIPTION)
VALUES
    ('RECID', N'Identificatore tecnico progressivo del record; non rappresenta la chiave business.'),
    ('CREATED_BY', N'Utente o processo che ha creato il record.'),
    ('CREATED_AT', N'Data e ora di creazione del record.'),
    ('MODIFIED_BY', N'Utente o processo che ha effettuato l''ultima modifica.'),
    ('MODIFIED_AT', N'Data e ora UTC dell''ultima modifica; nella sorgente guida l''estrazione incrementale.'),
    ('DELETED_BY', N'Utente o processo che ha effettuato la cancellazione logica.'),
    ('DELETED_AT', N'Data e ora della cancellazione logica, se presente.'),
    ('IS_DELETED', N'Indica se il record è stato cancellato logicamente: 1 sì, 0 no.'),
    ('VENDOR_CODE', N'Codice business univoco del fornitore.'),
    ('VENDOR_DESCRIPTION', N'Denominazione o descrizione del fornitore.'),
    ('TAX_IDENTIFIER', N'Identificativo fiscale del fornitore.'),
    ('COUNTRY_CODE', N'Codice del Paese secondo la codifica adottata dalla demo.'),
    ('CITY_DESCRIPTION', N'Nome della città associata all''anagrafica o al punto vendita.'),
    ('POSTAL_CODE', N'Codice postale dell''indirizzo del fornitore.'),
    ('ADDRESS_LINE_1', N'Prima riga dell''indirizzo del fornitore.'),
    ('IS_ACTIVE', N'Indica se l''anagrafica è attiva per l''operatività corrente.'),
    ('CUSTOMER_CODE', N'Codice business univoco del cliente.'),
    ('CUSTOMER_DESCRIPTION', N'Denominazione o descrizione del cliente.'),
    ('CUSTOMER_TYPE', N'Classificazione del cliente.'),
    ('PRODUCT_CODE', N'Codice business univoco del prodotto.'),
    ('PRODUCT_DESCRIPTION', N'Descrizione del prodotto riportata nell''anagrafica o nel documento.'),
    ('BRAND_DESCRIPTION', N'Descrizione della marca del prodotto.'),
    ('UNIT_OF_MEASURE_CODE', N'Codice dell''unità di misura utilizzata per quantità e prezzi.'),
    ('STORE_CODE', N'Codice business univoco del punto vendita.'),
    ('STORE_DESCRIPTION', N'Descrizione del punto vendita.'),
    ('OPEN_DATE', N'Data di apertura del punto vendita.'),
    ('WAREHOUSE_CODE', N'Codice business univoco del magazzino.'),
    ('WAREHOUSE_DESCRIPTION', N'Descrizione del magazzino.'),
    ('PURCHASE_ORDER_NUMBER', N'Numero business dell''ordine di acquisto.'),
    ('ORDER_DATE', N'Data dell''ordine.'),
    ('EXPECTED_DELIVERY_DATE', N'Data prevista per la consegna dell''ordine di acquisto.'),
    ('REQUESTED_DELIVERY_DATE', N'Data di consegna richiesta dal cliente.'),
    ('CURRENCY_CODE', N'Codice della valuta degli importi del documento.'),
    ('DOCUMENT_STATUS', N'Stato operativo del documento ERP.'),
    ('TOTAL_NET_AMOUNT', N'Importo netto complessivo del documento.'),
    ('TOTAL_TAX_AMOUNT', N'Importo complessivo delle imposte del documento.'),
    ('TOTAL_GROSS_AMOUNT', N'Importo lordo complessivo del documento.'),
    ('LINE_NUMBER', N'Numero progressivo della riga all''interno del documento.'),
    ('ORDERED_QUANTITY', N'Quantità ordinata nella riga.'),
    ('UNIT_PRICE', N'Prezzo unitario applicato nella riga.'),
    ('DISCOUNT_PERCENT', N'Percentuale di sconto applicata alla riga.'),
    ('NET_LINE_AMOUNT', N'Importo netto della riga.'),
    ('TAX_AMOUNT', N'Importo delle imposte calcolato per la riga.'),
    ('GROSS_LINE_AMOUNT', N'Importo lordo della riga, imposte incluse.'),
    ('PURCHASE_LOAD_NUMBER', N'Numero business della bolla di carico.'),
    ('LOAD_DATE', N'Data di ricevimento e carico della merce.'),
    ('PURCHASE_ORDER_LINE_NUMBER', N'Numero della riga dell''ordine di acquisto di riferimento.'),
    ('RECEIVED_QUANTITY', N'Quantità ricevuta nella riga della bolla di carico.'),
    ('PURCHASE_INVOICE_NUMBER', N'Numero business della fattura passiva.'),
    ('INVOICE_DATE', N'Data della fattura.'),
    ('PURCHASE_LOAD_LINE_NUMBER', N'Numero della riga della bolla di carico di riferimento.'),
    ('INVOICED_QUANTITY', N'Quantità fatturata nella riga.'),
    ('TAX_RATE_PERCENT', N'Percentuale dell''aliquota fiscale applicata alla riga.'),
    ('SALES_ORDER_NUMBER', N'Numero business dell''ordine di vendita.'),
    ('SALES_SHIPMENT_NUMBER', N'Numero business della bolla di spedizione.'),
    ('SHIPMENT_DATE', N'Data di spedizione della merce.'),
    ('SALES_ORDER_LINE_NUMBER', N'Numero della riga dell''ordine di vendita di riferimento.'),
    ('SHIPPED_QUANTITY', N'Quantità spedita nella riga della bolla.'),
    ('SALES_INVOICE_NUMBER', N'Numero business della fattura attiva.'),
    ('SALES_SHIPMENT_LINE_NUMBER', N'Numero della riga della bolla di spedizione di riferimento.'),
    ('MOVEMENT_NUMBER', N'Numero business univoco del movimento di magazzino.'),
    ('MOVEMENT_DATE', N'Data del movimento di magazzino.'),
    ('MOVEMENT_TYPE', N'Tipologia del movimento di magazzino, per esempio carico o scarico.'),
    ('SOURCE_DOCUMENT_NUMBER', N'Numero del documento ERP che ha generato il movimento.'),
    ('SOURCE_LINE_NUMBER', N'Numero della riga del documento che ha generato il movimento.'),
    ('QUANTITY_SIGNED', N'Quantità movimentata con segno: positiva per carichi e negativa per scarichi.'),
    ('SOURCE_DATABASE', N'Nome del database sorgente configurato per l''estrazione.'),
    ('SOURCE_SCHEMA', N'Nome dello schema sorgente configurato per l''estrazione.'),
    ('SOURCE_TABLE', N'Nome della tabella sorgente configurata per l''estrazione.'),
    ('TARGET_DATABASE', N'Nome del database di destinazione dell''ingestion.'),
    ('TARGET_SCHEMA', N'Nome dello schema di destinazione dell''ingestion.'),
    ('TARGET_TABLE', N'Nome della tabella di destinazione dell''ingestion.'),
    ('IS_ENABLED', N'Indica se la configurazione viene inclusa nell''orchestrazione SSIS.'),
    ('EXECUTION_ORDER', N'Ordine numerico di esecuzione della configurazione nel Master SSIS.'),
    ('PRIMARY_KEY_COLUMNS', N'Colonne della chiave business usate dal MERGE, separate dal carattere |.'),
    ('WATERMARK_COLUMN', N'Colonna sorgente usata per filtrare e avanzare il watermark.'),
    ('WATERMARK', N'Data e ora UTC di avvio dell''ultima ingestion completata con successo per la tabella.'),
    ('QUERY', N'SELECT sorgente configurata; deve restituire le colonne target e usare @WATERMARK_FROM.'),
    ('STATUS', N'Stato della configurazione o del tentativo: NOT_RUN, RUNNING, COMPLETED o FAILED.'),
    ('LAST_MASTER_RUN_ID', N'Identificativo del run Master SSIS più recente associato alla configurazione.'),
    ('LAST_STARTED_AT', N'Data e ora UTC di avvio dell''ultimo tentativo della configurazione.'),
    ('LAST_ENDED_AT', N'Data e ora UTC di conclusione dell''ultimo tentativo della configurazione.'),
    ('LAST_SUCCESSFUL_AT', N'Data e ora UTC dell''ultimo completamento riuscito.'),
    ('LAST_ERROR_MESSAGE', N'Messaggio dell''ultimo errore registrato per la configurazione.'),
    ('MASTER_RUN_ID', N'Identificativo condiviso dal run Master SSIS e dai relativi worker.'),
    ('STARTED_AT', N'Data e ora UTC di avvio del singolo tentativo di ingestion.'),
    ('ENDED_AT', N'Data e ora UTC di conclusione del singolo tentativo di ingestion.'),
    ('WATERMARK_FROM', N'Limite temporale iniziale usato dalla SELECT sorgente del tentativo.'),
    ('WATERMARK_TO', N'Data e ora UTC di avvio del tentativo, salvata come watermark solo se il caricamento termina con successo.'),
    ('ROWS_READ', N'Numero di righe sorgente elaborate dal MERGE.'),
    ('ROWS_INSERTED', N'Numero di righe inserite nella tabella target.'),
    ('ROWS_UPDATED', N'Numero di righe esistenti aggiornate nella tabella target.'),
    ('ERROR_NUMBER', N'Numero SQL Server associato all''errore del tentativo, se presente.'),
    ('ERROR_MESSAGE', N'Messaggio SQL Server dell''errore del tentativo, se presente.');
-- 3. Dizionario dei parametri della stored procedure chiamata dal Master SSIS.
CREATE TABLE #PARAMETER_DESCRIPTIONS
(
    PARAMETER_NAME SYSNAME NOT NULL PRIMARY KEY,
    DESCRIPTION NVARCHAR(1000) NOT NULL
);

INSERT #PARAMETER_DESCRIPTIONS (PARAMETER_NAME, DESCRIPTION)
VALUES
    ('@SOURCE_DATABASE', N'Database che contiene la tabella sorgente configurata.'),
    ('@SOURCE_SCHEMA', N'Schema che contiene la tabella sorgente configurata.'),
    ('@SOURCE_TABLE', N'Tabella sorgente identificata nella configurazione ETL.'),
    ('@MASTER_RUN_ID', N'Identificativo condiviso dal run Master SSIS corrente.');
    
-- Descrizioni dei parametri del generatore di flussi casuali.
CREATE TABLE #GENERATOR_PARAMETER_DESCRIPTIONS
(
    PARAMETER_NAME SYSNAME NOT NULL PRIMARY KEY,
    DESCRIPTION NVARCHAR(1000) NOT NULL
);

INSERT #GENERATOR_PARAMETER_DESCRIPTIONS (PARAMETER_NAME, DESCRIPTION)
VALUES
    ('@NUMBER_OF_FLOWS', N'Numero di flussi completi di acquisto e vendita da generare; valore ammesso da 1 a 10000.'),
    ('@FROM_DATE', N'Prima data possibile per gli ordini di acquisto generati.'),
    ('@TO_DATE', N'Ultima data possibile per gli ordini di acquisto generati; gli eventi successivi si estendono dopo questa data.');
    
-- 4. Coda unica delle proprietà da aggiungere o aggiornare.
CREATE TABLE #PROPERTY_QUEUE
(
    DATABASE_NAME SYSNAME NOT NULL,
    LEVEL0_TYPE VARCHAR(150) NULL,
    LEVEL0_NAME SYSNAME NULL,
    LEVEL1_TYPE VARCHAR(150) NULL,
    LEVEL1_NAME SYSNAME NULL,
    LEVEL2_TYPE VARCHAR(150) NULL,
    LEVEL2_NAME SYSNAME NULL,
    DESCRIPTION NVARCHAR(4000) NOT NULL
);

INSERT #PROPERTY_QUEUE
(
    DATABASE_NAME, LEVEL0_TYPE, LEVEL0_NAME,
    LEVEL1_TYPE, LEVEL1_NAME, LEVEL2_TYPE, LEVEL2_NAME, DESCRIPTION
)
VALUES
    ('ERP_SOURCE', NULL, NULL, NULL, NULL, NULL, NULL,
        N'Database operativo della demo: contiene il modello ERP retail e i dati sintetici di origine.'),
    ('ERP_LANDING', NULL, NULL, NULL, NULL, NULL, NULL,
        N'Database Landing della demo: replica le tabelle ERP e riceve i dati estratti da SSIS.'),
    ('ETL_CONTROL', NULL, NULL, NULL, NULL, NULL, NULL,
        N'Database di controllo ETL: conserva configurazioni, watermark e log dei caricamenti SSIS.'),
    ('ERP_SOURCE', 'SCHEMA', 'dbo', NULL, NULL, NULL, NULL,
        N'Schema che ospita le tabelle del sistema ERP sintetico.'),
    ('ERP_LANDING', 'SCHEMA', 'dbo', NULL, NULL, NULL, NULL,
        N'Schema che ospita la replica Landing delle tabelle ERP.'),
    ('ETL_CONTROL', 'SCHEMA', 'dbo', NULL, NULL, NULL, NULL,
        N'Schema che ospita configurazioni, log e stored procedure di controllo ETL.');

-- Le stesse definizioni ERP vengono applicate sia alla sorgente sia alla Landing.
INSERT #PROPERTY_QUEUE
(
    DATABASE_NAME, LEVEL0_TYPE, LEVEL0_NAME,
    LEVEL1_TYPE, LEVEL1_NAME, LEVEL2_TYPE, LEVEL2_NAME, DESCRIPTION
)
SELECT
    D.DATABASE_NAME, 'SCHEMA', 'dbo', 'TABLE', T.TABLE_NAME, NULL, NULL, T.DESCRIPTION
FROM #TABLE_DESCRIPTIONS AS T
CROSS JOIN
(
    VALUES ('ERP_SOURCE', 'ERP'), ('ERP_LANDING', 'ERP'), ('ETL_CONTROL', 'CONTROL')
) AS D(DATABASE_NAME, DATABASE_SCOPE)
WHERE T.DATABASE_SCOPE = D.DATABASE_SCOPE;

-- 5. Aggiunge una descrizione italiana a ogni colonna effettivamente creata.
DECLARE @DATABASES TABLE
(
    DATABASE_NAME SYSNAME NOT NULL PRIMARY KEY,
    DATABASE_SCOPE VARCHAR(10) NOT NULL
);

INSERT @DATABASES (DATABASE_NAME, DATABASE_SCOPE)
VALUES ('ERP_SOURCE', 'ERP'), ('ERP_LANDING', 'ERP'), ('ETL_CONTROL', 'CONTROL');

DECLARE
    @DATABASE_NAME SYSNAME,
    @DATABASE_SCOPE VARCHAR(10),
    @METADATA_SQL NVARCHAR(MAX),
    @MISSING_TABLE_COUNT BIGINT,
    @MISSING_COLUMN_COUNT BIGINT;

DECLARE DATABASES CURSOR LOCAL FAST_FORWARD FOR
    SELECT DATABASE_NAME, DATABASE_SCOPE
    FROM @DATABASES;

OPEN DATABASES;
FETCH NEXT FROM DATABASES INTO @DATABASE_NAME, @DATABASE_SCOPE;

WHILE @@FETCH_STATUS = 0
BEGIN
    SET @METADATA_SQL = N'
        INSERT #PROPERTY_QUEUE
        (
            DATABASE_NAME, LEVEL0_TYPE, LEVEL0_NAME,
            LEVEL1_TYPE, LEVEL1_NAME, LEVEL2_TYPE, LEVEL2_NAME, DESCRIPTION
        )
        SELECT
            @DATABASE_NAME, ''SCHEMA'', S.name, ''TABLE'', T.name,
            ''COLUMN'', C.name, D.DESCRIPTION
        FROM ' + QUOTENAME(@DATABASE_NAME) + N'.sys.tables AS T
        INNER JOIN ' + QUOTENAME(@DATABASE_NAME) + N'.sys.schemas AS S
            ON S.schema_id = T.schema_id
        INNER JOIN ' + QUOTENAME(@DATABASE_NAME) + N'.sys.columns AS C
            ON C.object_id = T.object_id
        INNER JOIN #TABLE_DESCRIPTIONS AS TD
            ON TD.DATABASE_SCOPE = @DATABASE_SCOPE
           AND TD.TABLE_NAME = T.name
        INNER JOIN #COLUMN_DESCRIPTIONS AS D
            ON D.COLUMN_NAME = C.name
        WHERE S.name = N''dbo'';

        SELECT @MISSING_COLUMN_COUNT = COUNT_BIG(*)
        FROM ' + QUOTENAME(@DATABASE_NAME) + N'.sys.tables AS T
        INNER JOIN ' + QUOTENAME(@DATABASE_NAME) + N'.sys.schemas AS S
            ON S.schema_id = T.schema_id
        INNER JOIN ' + QUOTENAME(@DATABASE_NAME) + N'.sys.columns AS C
            ON C.object_id = T.object_id
        INNER JOIN #TABLE_DESCRIPTIONS AS TD
            ON TD.DATABASE_SCOPE = @DATABASE_SCOPE
           AND TD.TABLE_NAME = T.name
        LEFT JOIN #COLUMN_DESCRIPTIONS AS D
            ON D.COLUMN_NAME = C.name
        WHERE S.name = N''dbo''
          AND D.COLUMN_NAME IS NULL;';

    SET @METADATA_SQL += N'
        SELECT @MISSING_TABLE_COUNT = COUNT_BIG(*)
        FROM ' + QUOTENAME(@DATABASE_NAME) + N'.sys.tables AS T
        INNER JOIN ' + QUOTENAME(@DATABASE_NAME) + N'.sys.schemas AS S
            ON S.schema_id = T.schema_id
        LEFT JOIN #TABLE_DESCRIPTIONS AS TD
            ON TD.DATABASE_SCOPE = @DATABASE_SCOPE
           AND TD.TABLE_NAME = T.name
        WHERE S.name = N''dbo''
          AND TD.TABLE_NAME IS NULL;';

    EXEC sys.sp_executesql
        @METADATA_SQL,
        N'@DATABASE_NAME SYSNAME,
          @DATABASE_SCOPE VARCHAR(10),
          @MISSING_TABLE_COUNT BIGINT OUTPUT,
          @MISSING_COLUMN_COUNT BIGINT OUTPUT',
        @DATABASE_NAME = @DATABASE_NAME,
        @DATABASE_SCOPE = @DATABASE_SCOPE,
        @MISSING_TABLE_COUNT = @MISSING_TABLE_COUNT OUTPUT,
        @MISSING_COLUMN_COUNT = @MISSING_COLUMN_COUNT OUTPUT;

    IF @MISSING_TABLE_COUNT > 0
        THROW 51000, N'Manca una descrizione italiana per una o più tabelle dbo.', 1;

    IF @MISSING_COLUMN_COUNT > 0
        THROW 51001, N'Manca una descrizione italiana per una o più colonne.', 1;

    -- 6. Documenta vincoli PK, UNIQUE, DEFAULT e CHECK con il loro scopo
    -- e, quando disponibile, con le colonne o la regola SQL associata.
    SET @METADATA_SQL = N'
        INSERT #PROPERTY_QUEUE
        (
            DATABASE_NAME, LEVEL0_TYPE, LEVEL0_NAME,
            LEVEL1_TYPE, LEVEL1_NAME, LEVEL2_TYPE, LEVEL2_NAME, DESCRIPTION
        )
        SELECT
            @DATABASE_NAME, ''SCHEMA'', S.name, ''TABLE'', T.name,
            ''CONSTRAINT'', O.name,
            CASE O.type
                WHEN ''PK'' THEN N''Chiave primaria sulle colonne: ''
                    + COALESCE(K.COLUMN_LIST, N''non rilevate'') + N''.''
                WHEN ''UQ'' THEN N''Vincolo di unicità sulle colonne: ''
                    + COALESCE(K.COLUMN_LIST, N''non rilevate'') + N''.''
                WHEN ''D'' THEN N''Valore predefinito definito come ''
                    + COALESCE(DC.definition, N''non specificato'') + N''.''
                WHEN ''C'' THEN N''Regola di validità definita come ''
                    + COALESCE(CC.definition, N''non specificata'') + N''.''
            END
        FROM ' + QUOTENAME(@DATABASE_NAME) + N'.sys.objects AS O
        INNER JOIN ' + QUOTENAME(@DATABASE_NAME) + N'.sys.tables AS T
            ON T.object_id = O.parent_object_id
        INNER JOIN ' + QUOTENAME(@DATABASE_NAME) + N'.sys.schemas AS S
            ON S.schema_id = T.schema_id
        LEFT JOIN ' + QUOTENAME(@DATABASE_NAME) + N'.sys.key_constraints AS KC
            ON KC.object_id = O.object_id
        LEFT JOIN ' + QUOTENAME(@DATABASE_NAME) + N'.sys.default_constraints AS DC
            ON DC.object_id = O.object_id
        LEFT JOIN ' + QUOTENAME(@DATABASE_NAME) + N'.sys.check_constraints AS CC
            ON CC.object_id = O.object_id
        OUTER APPLY
        (
            SELECT STRING_AGG(CONVERT(NVARCHAR(MAX), QUOTENAME(C.name)), N'', '')
                WITHIN GROUP (ORDER BY IC.key_ordinal) AS COLUMN_LIST
            FROM ' + QUOTENAME(@DATABASE_NAME) + N'.sys.index_columns AS IC
            INNER JOIN ' + QUOTENAME(@DATABASE_NAME) + N'.sys.columns AS C
                ON C.object_id = IC.object_id
               AND C.column_id = IC.column_id
            WHERE IC.object_id = O.parent_object_id
              AND IC.index_id = KC.unique_index_id
              AND IC.key_ordinal > 0
        ) AS K
        WHERE S.name = N''dbo''
          AND O.type IN (''PK'', ''UQ'', ''D'', ''C'');';

    EXEC sys.sp_executesql
        @METADATA_SQL,
        N'@DATABASE_NAME SYSNAME',
        @DATABASE_NAME = @DATABASE_NAME;

    -- Documenta anche gli indici, inclusi quelli creati a supporto dei vincoli.
    SET @METADATA_SQL = N'
        INSERT #PROPERTY_QUEUE
        (
            DATABASE_NAME, LEVEL0_TYPE, LEVEL0_NAME,
            LEVEL1_TYPE, LEVEL1_NAME, LEVEL2_TYPE, LEVEL2_NAME, DESCRIPTION
        )
        SELECT
            @DATABASE_NAME, ''SCHEMA'', S.name, ''TABLE'', T.name,
            ''INDEX'', I.name,
            N''Indice '' + CASE WHEN I.is_unique = 1 THEN N''univoco'' ELSE N''non univoco'' END
                + N'' sulle colonne: '' + COALESCE(COLUMN_LIST.COLUMNS, N''non rilevate'') + N''.''
        FROM ' + QUOTENAME(@DATABASE_NAME) + N'.sys.indexes AS I
        INNER JOIN ' + QUOTENAME(@DATABASE_NAME) + N'.sys.tables AS T
            ON T.object_id = I.object_id
        INNER JOIN ' + QUOTENAME(@DATABASE_NAME) + N'.sys.schemas AS S
            ON S.schema_id = T.schema_id
        OUTER APPLY
        (
            SELECT STRING_AGG(
                CONVERT(NVARCHAR(MAX), QUOTENAME(C.name)
                    + CASE WHEN IC.is_included_column = 1 THEN N'' (inclusa)'' ELSE N'''' END),
                N'', '')
                WITHIN GROUP (ORDER BY IC.is_included_column, IC.key_ordinal, IC.index_column_id)
                AS COLUMNS
            FROM ' + QUOTENAME(@DATABASE_NAME) + N'.sys.index_columns AS IC
            INNER JOIN ' + QUOTENAME(@DATABASE_NAME) + N'.sys.columns AS C
                ON C.object_id = IC.object_id
               AND C.column_id = IC.column_id
            WHERE IC.object_id = I.object_id
              AND IC.index_id = I.index_id
        ) AS COLUMN_LIST
        WHERE S.name = N''dbo''
          AND I.index_id > 0
          AND I.name IS NOT NULL
          AND I.is_hypothetical = 0;';

    EXEC sys.sp_executesql
        @METADATA_SQL,
        N'@DATABASE_NAME SYSNAME',
        @DATABASE_NAME = @DATABASE_NAME;

    FETCH NEXT FROM DATABASES INTO @DATABASE_NAME, @DATABASE_SCOPE;
END;

CLOSE DATABASES;
DEALLOCATE DATABASES;

-- 7. Verifica e documenta le viste Landing e tutte le rispettive colonne.
DECLARE @MISSING_VIEW_COUNT BIGINT;
DECLARE @MISSING_VIEW_COLUMN_COUNT BIGINT;

SELECT @MISSING_VIEW_COUNT = COUNT_BIG(*)
FROM #VIEW_DESCRIPTIONS AS D
LEFT JOIN ERP_LANDING.sys.views AS V
    ON V.name = D.VIEW_NAME
LEFT JOIN ERP_LANDING.sys.schemas AS S
    ON S.schema_id = V.schema_id
   AND S.name = 'dbo'
WHERE V.object_id IS NULL
   OR S.schema_id IS NULL;

IF @MISSING_VIEW_COUNT > 0
    THROW 51004, N'Manca una o più viste Landing previste dal dizionario delle descrizioni.', 1;

SELECT @MISSING_VIEW_COUNT = COUNT_BIG(*)
FROM ERP_LANDING.sys.views AS V
INNER JOIN ERP_LANDING.sys.schemas AS S
    ON S.schema_id = V.schema_id
LEFT JOIN #VIEW_DESCRIPTIONS AS D
    ON D.VIEW_NAME = V.name
WHERE S.name = 'dbo'
  AND D.VIEW_NAME IS NULL;

IF @MISSING_VIEW_COUNT > 0
    THROW 51005, N'Manca una descrizione italiana per una o più viste dbo di ERP_LANDING.', 1;

SELECT @MISSING_VIEW_COLUMN_COUNT = COUNT_BIG(*)
FROM ERP_LANDING.sys.views AS V
INNER JOIN ERP_LANDING.sys.schemas AS S
    ON S.schema_id = V.schema_id
INNER JOIN ERP_LANDING.sys.columns AS C
    ON C.object_id = V.object_id
INNER JOIN #VIEW_DESCRIPTIONS AS VD
    ON VD.VIEW_NAME = V.name
LEFT JOIN #VIEW_COLUMN_DESCRIPTIONS AS CD
    ON CD.VIEW_NAME = V.name
   AND CD.COLUMN_NAME = C.name
WHERE S.name = 'dbo'
  AND CD.COLUMN_NAME IS NULL;

IF @MISSING_VIEW_COLUMN_COUNT > 0
    THROW 51006, N'Manca una descrizione italiana per una o più colonne delle viste Landing.', 1;

SELECT @MISSING_VIEW_COLUMN_COUNT = COUNT_BIG(*)
FROM #VIEW_COLUMN_DESCRIPTIONS AS CD
LEFT JOIN ERP_LANDING.sys.views AS V
    ON V.name = CD.VIEW_NAME
LEFT JOIN ERP_LANDING.sys.schemas AS S
    ON S.schema_id = V.schema_id
   AND S.name = 'dbo'
LEFT JOIN ERP_LANDING.sys.columns AS C
    ON C.object_id = V.object_id
   AND C.name = CD.COLUMN_NAME
WHERE V.object_id IS NULL
   OR S.schema_id IS NULL
   OR C.column_id IS NULL;

IF @MISSING_VIEW_COLUMN_COUNT > 0
    THROW 51007, N'Il dizionario contiene una descrizione associata a una vista o colonna inesistente.', 1;

INSERT #PROPERTY_QUEUE
(
    DATABASE_NAME, LEVEL0_TYPE, LEVEL0_NAME,
    LEVEL1_TYPE, LEVEL1_NAME, LEVEL2_TYPE, LEVEL2_NAME, DESCRIPTION
)
SELECT
    'ERP_LANDING', 'SCHEMA', S.name, 'VIEW', V.name, NULL, NULL, D.DESCRIPTION
FROM #VIEW_DESCRIPTIONS AS D
INNER JOIN ERP_LANDING.sys.views AS V
    ON V.name = D.VIEW_NAME
INNER JOIN ERP_LANDING.sys.schemas AS S
    ON S.schema_id = V.schema_id
   AND S.name = 'dbo';

INSERT #PROPERTY_QUEUE
(
    DATABASE_NAME, LEVEL0_TYPE, LEVEL0_NAME,
    LEVEL1_TYPE, LEVEL1_NAME, LEVEL2_TYPE, LEVEL2_NAME, DESCRIPTION
)
SELECT
    'ERP_LANDING', 'SCHEMA', S.name, 'VIEW', V.name,
    'COLUMN', C.name, D.DESCRIPTION
FROM #VIEW_COLUMN_DESCRIPTIONS AS D
INNER JOIN ERP_LANDING.sys.views AS V
    ON V.name = D.VIEW_NAME
INNER JOIN ERP_LANDING.sys.schemas AS S
    ON S.schema_id = V.schema_id
   AND S.name = 'dbo'
INNER JOIN ERP_LANDING.sys.columns AS C
    ON C.object_id = V.object_id
   AND C.name = D.COLUMN_NAME;

-- 8. Aggiunge la descrizione della stored procedure e di tutti i suoi parametri.
INSERT #PROPERTY_QUEUE
(
    DATABASE_NAME, LEVEL0_TYPE, LEVEL0_NAME,
    LEVEL1_TYPE, LEVEL1_NAME, LEVEL2_TYPE, LEVEL2_NAME, DESCRIPTION
)
VALUES
(
    'ETL_CONTROL', 'SCHEMA', 'dbo', 'PROCEDURE', 'sp_Run_ETL_Ingestion',
    NULL, NULL,
    N'Esegue il MERGE incrementale di una tabella configurata, registra l''esito e aggiorna il watermark solo in caso di successo.'
);

INSERT #PROPERTY_QUEUE
(
    DATABASE_NAME, LEVEL0_TYPE, LEVEL0_NAME,
    LEVEL1_TYPE, LEVEL1_NAME, LEVEL2_TYPE, LEVEL2_NAME, DESCRIPTION
)
SELECT
    'ETL_CONTROL', 'SCHEMA', 'dbo', 'PROCEDURE', 'sp_Run_ETL_Ingestion',
    'PARAMETER', P.PARAMETER_NAME, P.DESCRIPTION
FROM #PARAMETER_DESCRIPTIONS AS P;

INSERT #PROPERTY_QUEUE
(
    DATABASE_NAME, LEVEL0_TYPE, LEVEL0_NAME,
    LEVEL1_TYPE, LEVEL1_NAME, LEVEL2_TYPE, LEVEL2_NAME, DESCRIPTION
)
VALUES
(
    'ERP_SOURCE', 'SCHEMA', 'dbo', 'PROCEDURE', 'sp_Generate_Random_Retail_Transactions',
    NULL, NULL,
    N'Genera un nuovo lotto casuale di flussi ERP retail collegati, con documenti di acquisto, vendita, fatture e movimenti di magazzino coerenti.'
);

INSERT #PROPERTY_QUEUE
(
    DATABASE_NAME, LEVEL0_TYPE, LEVEL0_NAME,
    LEVEL1_TYPE, LEVEL1_NAME, LEVEL2_TYPE, LEVEL2_NAME, DESCRIPTION
)
SELECT
    'ERP_SOURCE', 'SCHEMA', 'dbo', 'PROCEDURE', 'sp_Generate_Random_Retail_Transactions',
    'PARAMETER', P.PARAMETER_NAME, P.DESCRIPTION
FROM #GENERATOR_PARAMETER_DESCRIPTIONS AS P;

-- 9. Verifica che il dizionario descriva tutti i parametri delle procedure.
DECLARE @MISSING_PARAMETER_COUNT BIGINT;

SELECT @MISSING_PARAMETER_COUNT = COUNT_BIG(*)
FROM ETL_CONTROL.sys.parameters AS P
INNER JOIN ETL_CONTROL.sys.objects AS O ON O.object_id = P.object_id
INNER JOIN ETL_CONTROL.sys.schemas AS S ON S.schema_id = O.schema_id
LEFT JOIN #PARAMETER_DESCRIPTIONS AS D ON D.PARAMETER_NAME = P.name
WHERE S.name = 'dbo'
  AND O.name = 'sp_Run_ETL_Ingestion'
  AND P.parameter_id > 0
  AND D.PARAMETER_NAME IS NULL;

IF @MISSING_PARAMETER_COUNT > 0
    THROW 51002, N'Manca una descrizione italiana per uno o più parametri della procedura.', 1;

SELECT @MISSING_PARAMETER_COUNT = COUNT_BIG(*)
FROM ERP_SOURCE.sys.parameters AS P
INNER JOIN ERP_SOURCE.sys.objects AS O ON O.object_id = P.object_id
INNER JOIN ERP_SOURCE.sys.schemas AS S ON S.schema_id = O.schema_id
LEFT JOIN #GENERATOR_PARAMETER_DESCRIPTIONS AS D ON D.PARAMETER_NAME = P.name
WHERE S.name = 'dbo'
  AND O.name = 'sp_Generate_Random_Retail_Transactions'
  AND P.parameter_id > 0
  AND D.PARAMETER_NAME IS NULL;

IF @MISSING_PARAMETER_COUNT > 0
    THROW 51003, N'Manca una descrizione italiana per uno o più parametri del generatore casuale.', 1;

-- 10. Inserisce le proprietà mancanti e aggiorna quelle già presenti.
DECLARE
    @PROPERTY_DATABASE SYSNAME,
    @LEVEL0_TYPE VARCHAR(150),
    @LEVEL0_NAME SYSNAME,
    @LEVEL1_TYPE VARCHAR(150),
    @LEVEL1_NAME SYSNAME,
    @LEVEL2_TYPE VARCHAR(150),
    @LEVEL2_NAME SYSNAME,
    @PROPERTY_DESCRIPTION NVARCHAR(4000),
    @PROPERTY_SQL NVARCHAR(MAX),
    @UPDATE_PROPERTY_SQL NVARCHAR(MAX);

DECLARE PROPERTIES CURSOR LOCAL FAST_FORWARD FOR
    SELECT
        DATABASE_NAME, LEVEL0_TYPE, LEVEL0_NAME,
        LEVEL1_TYPE, LEVEL1_NAME, LEVEL2_TYPE, LEVEL2_NAME, DESCRIPTION
    FROM #PROPERTY_QUEUE;

OPEN PROPERTIES;
FETCH NEXT FROM PROPERTIES INTO
    @PROPERTY_DATABASE, @LEVEL0_TYPE, @LEVEL0_NAME,
    @LEVEL1_TYPE, @LEVEL1_NAME, @LEVEL2_TYPE, @LEVEL2_NAME, @PROPERTY_DESCRIPTION;

WHILE @@FETCH_STATUS = 0
BEGIN
    SET @PROPERTY_SQL =
        N'USE ' + QUOTENAME(@PROPERTY_DATABASE) + N';
        EXEC sys.sp_addextendedproperty
            @name = @PROPERTY_NAME,
            @value = @PROPERTY_DESCRIPTION,
            @level0type = @LEVEL0_TYPE, @level0name = @LEVEL0_NAME,
            @level1type = @LEVEL1_TYPE, @level1name = @LEVEL1_NAME,
            @level2type = @LEVEL2_TYPE, @level2name = @LEVEL2_NAME;';

    SET @UPDATE_PROPERTY_SQL =
        REPLACE(@PROPERTY_SQL, N'sp_addextendedproperty', N'sp_updateextendedproperty');

    BEGIN TRY
        EXEC sys.sp_executesql
            @PROPERTY_SQL,
            N'@PROPERTY_NAME SYSNAME, @PROPERTY_DESCRIPTION NVARCHAR(4000),
              @LEVEL0_TYPE VARCHAR(150), @LEVEL0_NAME SYSNAME,
              @LEVEL1_TYPE VARCHAR(150), @LEVEL1_NAME SYSNAME,
              @LEVEL2_TYPE VARCHAR(150), @LEVEL2_NAME SYSNAME',
            @PROPERTY_NAME = N'MS_Description',
            @PROPERTY_DESCRIPTION = @PROPERTY_DESCRIPTION,
            @LEVEL0_TYPE = @LEVEL0_TYPE,
            @LEVEL0_NAME = @LEVEL0_NAME,
            @LEVEL1_TYPE = @LEVEL1_TYPE,
            @LEVEL1_NAME = @LEVEL1_NAME,
            @LEVEL2_TYPE = @LEVEL2_TYPE,
            @LEVEL2_NAME = @LEVEL2_NAME;
    END TRY
    BEGIN CATCH
        -- 15233 indica che la proprietà esiste già: in tal caso aggiorna il testo.
        IF ERROR_NUMBER() <> 15233
            THROW;

        EXEC sys.sp_executesql
            @UPDATE_PROPERTY_SQL,
            N'@PROPERTY_NAME SYSNAME, @PROPERTY_DESCRIPTION NVARCHAR(4000),
              @LEVEL0_TYPE VARCHAR(150), @LEVEL0_NAME SYSNAME,
              @LEVEL1_TYPE VARCHAR(150), @LEVEL1_NAME SYSNAME,
              @LEVEL2_TYPE VARCHAR(150), @LEVEL2_NAME SYSNAME',
            @PROPERTY_NAME = N'MS_Description',
            @PROPERTY_DESCRIPTION = @PROPERTY_DESCRIPTION,
            @LEVEL0_TYPE = @LEVEL0_TYPE,
            @LEVEL0_NAME = @LEVEL0_NAME,
            @LEVEL1_TYPE = @LEVEL1_TYPE,
            @LEVEL1_NAME = @LEVEL1_NAME,
            @LEVEL2_TYPE = @LEVEL2_TYPE,
            @LEVEL2_NAME = @LEVEL2_NAME;
    END CATCH;

    FETCH NEXT FROM PROPERTIES INTO
        @PROPERTY_DATABASE, @LEVEL0_TYPE, @LEVEL0_NAME,
        @LEVEL1_TYPE, @LEVEL1_NAME, @LEVEL2_TYPE, @LEVEL2_NAME, @PROPERTY_DESCRIPTION;
END;

CLOSE PROPERTIES;
DEALLOCATE PROPERTIES;
GO
