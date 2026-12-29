-- Crea le viste DWH destinate ai report e al modello semantico.
-- I nomi delle colonne sono leggibili nel front-end; i dati restano nelle tabelle DWH.
USE BI_L1_DWH;
GO

SET ANSI_NULLS ON;
GO

SET QUOTED_IDENTIFIER ON;
GO

-- Espone tutti gli attributi della dimensione prodotto senza filtrare le righe.
CREATE OR ALTER VIEW dbo.vwDimProduct
AS
SELECT
    P.ProductKey AS [Product Key],
    P.ProductCode AS [Product Code],
    P.ProductDescription AS [Product Description],
    P.BrandDescription AS [Brand Description],
    P.UnitOfMeasureCode AS [Unit Of Measure Code],
    P.IsActive AS [Is Active],
    P.CreatedAt AS [Created At],
    P.ModifiedAt AS [Modified At],
    P.IsDeleted AS [Is Deleted],
    P.DeletedAt AS [Deleted At]
FROM dbo.DimProduct AS P;
GO

-- Espone tutti gli attributi della dimensione cliente senza filtrare le righe.
CREATE OR ALTER VIEW dbo.vwDimClient
AS
SELECT
    C.ClientKey AS [Client Key],
    C.CustomerCode AS [Customer Code],
    C.CustomerDescription AS [Customer Description],
    C.CustomerType AS [Customer Type],
    C.CountryCode AS [Country Code],
    C.CityDescription AS [City Description],
    C.IsActive AS [Is Active],
    C.CreatedAt AS [Created At],
    C.ModifiedAt AS [Modified At],
    C.IsDeleted AS [Is Deleted],
    C.DeletedAt AS [Deleted At]
FROM dbo.DimClient AS C;
GO

-- Espone una riga per riga fattura, incluse le righe con testata mancante.
CREATE OR ALTER VIEW dbo.vwFactSalesInvoice
AS
SELECT
    F.SalesInvoiceNumber AS [Sales Invoice Number],
    F.SalesInvoiceLineNumber AS [Sales Invoice Line Number],
    F.ClientKey AS [Client Key],
    F.ProductKey AS [Product Key],
    F.SalesShipmentNumber AS [Sales Shipment Number],
    F.SalesShipmentLineNumber AS [Sales Shipment Line Number],
    F.InvoiceDate AS [Invoice Date],
    F.StoreCode AS [Store Code],
    F.CurrencyCode AS [Currency Code],
    F.DocumentStatus AS [Document Status],
    F.InvoicedQuantity AS [Invoiced Quantity],
    F.UnitOfMeasureCode AS [Unit Of Measure Code],
    F.UnitPrice AS [Unit Price],
    F.DiscountPercent AS [Discount Percent],
    F.NetLineAmount AS [Net Line Amount],
    F.TaxRatePercent AS [Tax Rate Percent],
    F.TaxAmount AS [Tax Amount],
    F.GrossLineAmount AS [Gross Line Amount],
    F.SourceModifiedAt AS [Source Modified At],
    F.IsDeleted AS [Is Deleted],
    F.IsInvoiceHeaderMissing AS [Is Invoice Header Missing]
FROM dbo.FactSalesInvoice AS F;
GO
