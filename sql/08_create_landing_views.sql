USE ERP_LANDING;
GO

SET ANSI_NULLS ON;
GO

SET QUOTED_IDENTIFIER ON;
GO

-- La chiave della dimensione è il codice business della sorgente.
-- La vista mantiene anche il codice esplicito, pur avendo lo stesso valore
-- di ProductKey, e include le anagrafiche inattive o cancellate logicamente.
CREATE OR ALTER VIEW dbo.vwDimProduct
AS
SELECT
    P.PRODUCT_CODE AS ProductKey,
    P.PRODUCT_CODE AS ProductCode,
    P.PRODUCT_DESCRIPTION AS ProductDescription,
    P.BRAND_DESCRIPTION AS BrandDescription,
    P.UNIT_OF_MEASURE_CODE AS UnitOfMeasureCode,
    P.IS_ACTIVE AS IsActive,
    P.CREATED_AT AS CreatedAt,
    P.MODIFIED_AT AS ModifiedAt,
    P.IS_DELETED AS IsDeleted,
    P.DELETED_AT AS DeletedAt
FROM dbo.PRODUCT AS P;
GO

-- ClientKey riprende la chiave business CUSTOMER_CODE.
-- Non si filtrano le anagrafiche inattive o cancellate logicamente,
-- così i fatti storici possono continuare a riferirsi al cliente.
CREATE OR ALTER VIEW dbo.vwDimClient
AS
SELECT
    C.CUSTOMER_CODE AS ClientKey,
    C.CUSTOMER_CODE AS CustomerCode,
    C.CUSTOMER_DESCRIPTION AS CustomerDescription,
    C.CUSTOMER_TYPE AS CustomerType,
    C.COUNTRY_CODE AS CountryCode,
    C.CITY_DESCRIPTION AS CityDescription,
    C.IS_ACTIVE AS IsActive,
    C.CREATED_AT AS CreatedAt,
    C.MODIFIED_AT AS ModifiedAt,
    C.IS_DELETED AS IsDeleted,
    C.DELETED_AT AS DeletedAt
FROM dbo.CUSTOMER AS C;
GO

-- La grana è una riga per riga fattura: la chiave business è composta
-- da SalesInvoiceNumber e SalesInvoiceLineNumber.
-- Il timestamp considera sia la riga sia la testata: una modifica alla
-- testata rende nuovamente selezionabili tutte le righe della fattura.
-- Il LEFT JOIN conserva eventuali righe orfane e le segnala esplicitamente;
-- il caricamento DWH dovrà gestirle come errore o eccezione, non scartarle.
-- Gli importi della testata non sono esposti come misure, perché si
-- ripeterebbero su ogni riga e verrebbero conteggiati più volte.
CREATE OR ALTER VIEW dbo.vwFactSalesInvoice
AS
SELECT
    L.SALES_INVOICE_NUMBER AS SalesInvoiceNumber,
    L.LINE_NUMBER AS SalesInvoiceLineNumber,
    H.CUSTOMER_CODE AS ClientKey,
    L.PRODUCT_CODE AS ProductKey,
    L.SALES_SHIPMENT_NUMBER AS SalesShipmentNumber,
    L.SALES_SHIPMENT_LINE_NUMBER AS SalesShipmentLineNumber,
    H.INVOICE_DATE AS InvoiceDate,
    H.STORE_CODE AS StoreCode,
    H.CURRENCY_CODE AS CurrencyCode,
    H.DOCUMENT_STATUS AS DocumentStatus,
    L.INVOICED_QUANTITY AS InvoicedQuantity,
    L.UNIT_OF_MEASURE_CODE AS UnitOfMeasureCode,
    L.UNIT_PRICE AS UnitPrice,
    L.DISCOUNT_PERCENT AS DiscountPercent,
    L.NET_LINE_AMOUNT AS NetLineAmount,
    L.TAX_RATE_PERCENT AS TaxRatePercent,
    L.TAX_AMOUNT AS TaxAmount,
    L.GROSS_LINE_AMOUNT AS GrossLineAmount,
    GREATEST(L.MODIFIED_AT, H.MODIFIED_AT) AS SourceModifiedAt,
    CONVERT
    (
        BIT,
        CASE
            WHEN L.IS_DELETED = 1 OR H.IS_DELETED = 1 THEN 1
            ELSE 0
        END
    ) AS IsDeleted,
    CONVERT
    (
        BIT,
        CASE WHEN H.SALES_INVOICE_NUMBER IS NULL THEN 1 ELSE 0 END
    ) AS IsInvoiceHeaderMissing
FROM dbo.SALES_INVOICE_LINE AS L
LEFT JOIN dbo.SALES_INVOICE_HEADER AS H
    ON H.SALES_INVOICE_NUMBER = L.SALES_INVOICE_NUMBER;
GO
