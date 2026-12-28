-- Crea i database della piattaforma se non esistono già.
-- Non elimina né ricrea i database presenti.

-- Sorgente ERP sintetica.
IF DB_ID('ERP_SOURCE') IS NULL
    CREATE DATABASE ERP_SOURCE;
GO

-- Replica delle tabelle ERP e viste di integrazione nello schema stg.
IF DB_ID('BI_L0_STAGE') IS NULL
    CREATE DATABASE BI_L0_STAGE;
GO

-- Tabelle dimensionali e fatti materializzati.
IF DB_ID('BI_L1_DWH') IS NULL
    CREATE DATABASE BI_L1_DWH;
GO

-- Configurazioni, watermark, log e procedure dei caricamenti ETL.
IF DB_ID('BI_CONTROL') IS NULL
    CREATE DATABASE BI_CONTROL;
GO
