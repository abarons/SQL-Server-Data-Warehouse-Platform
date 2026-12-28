-- Crea le tabelle DWH con colonne compatibili con le viste Stage.
-- I dati vengono caricati successivamente dalla procedura ETL DWH.
USE BI_L1_DWH;
GO

-- Dimensione prodotto, identificata dalla chiave business della vista.
CREATE TABLE dbo.DimProduct
(
    ProductKey VARCHAR(30) NOT NULL,
    ProductCode VARCHAR(30) NOT NULL,
    ProductDescription VARCHAR(150) NOT NULL,
    BrandDescription VARCHAR(100) NULL,
    UnitOfMeasureCode VARCHAR(10) NOT NULL,
    IsActive BIT NOT NULL,
    CreatedAt DATETIME NOT NULL,
    ModifiedAt DATETIME NOT NULL,
    IsDeleted BIT NOT NULL,
    DeletedAt DATETIME NULL,
    CONSTRAINT PK_DimProduct PRIMARY KEY (ProductKey)
);
GO

-- Dimensione cliente, identificata dalla chiave business della vista.
CREATE TABLE dbo.DimClient
(
    ClientKey VARCHAR(30) NOT NULL,
    CustomerCode VARCHAR(30) NOT NULL,
    CustomerDescription VARCHAR(150) NOT NULL,
    CustomerType VARCHAR(20) NOT NULL,
    CountryCode VARCHAR(3) NOT NULL,
    CityDescription VARCHAR(100) NOT NULL,
    IsActive BIT NOT NULL,
    CreatedAt DATETIME NOT NULL,
    ModifiedAt DATETIME NOT NULL,
    IsDeleted BIT NOT NULL,
    DeletedAt DATETIME NULL,
    CONSTRAINT PK_DimClient PRIMARY KEY (ClientKey)
);
GO

-- Fact a grana riga fattura; i campi della testata possono essere NULL.
-- Non si impongono foreign key verso le dimensioni, per mantenere anche gli orfani.
CREATE TABLE dbo.FactSalesInvoice
(
    SalesInvoiceNumber VARCHAR(30) NOT NULL,
    SalesInvoiceLineNumber INT NOT NULL,
    ClientKey VARCHAR(30) NULL,
    ProductKey VARCHAR(30) NOT NULL,
    SalesShipmentNumber VARCHAR(30) NOT NULL,
    SalesShipmentLineNumber INT NOT NULL,
    InvoiceDate DATETIME NULL,
    StoreCode VARCHAR(30) NULL,
    CurrencyCode VARCHAR(3) NULL,
    DocumentStatus VARCHAR(20) NULL,
    InvoicedQuantity DECIMAL(18,3) NOT NULL,
    UnitOfMeasureCode VARCHAR(10) NOT NULL,
    UnitPrice DECIMAL(18,4) NOT NULL,
    DiscountPercent DECIMAL(9,4) NOT NULL,
    NetLineAmount DECIMAL(18,2) NOT NULL,
    TaxRatePercent DECIMAL(9,4) NOT NULL,
    TaxAmount DECIMAL(18,2) NOT NULL,
    GrossLineAmount DECIMAL(18,2) NOT NULL,
    SourceModifiedAt DATETIME NOT NULL,
    IsDeleted BIT NOT NULL,
    IsInvoiceHeaderMissing BIT NOT NULL,
    CONSTRAINT PK_FactSalesInvoice PRIMARY KEY (SalesInvoiceNumber, SalesInvoiceLineNumber)
);
GO
