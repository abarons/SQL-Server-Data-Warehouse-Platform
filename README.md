# On-Premises Microsoft Data Platform Demo

A synthetic Microsoft on-premises data platform built around SQL Server 2025. The project includes a retail ERP source, a staging layer, ETL control metadata, a dimensional warehouse, and an Analysis Services tabular model.

All business data in the scripts is fictional.

## Architecture

### Data flow

```mermaid
flowchart LR
    subgraph ERP["ERP_SOURCE"]
        SRC[("dbo<br/>ERP tables")]
    end

    subgraph STAGE["BI_L0_STAGE"]
        RAW[("stg<br/>ERP table replicas")]
        VP["stg.vwDimProduct"]
        VC["stg.vwDimClient"]
        VF["stg.vwFactSalesInvoice"]
        RAW --> VP
        RAW --> VC
        RAW --> VF
    end

    subgraph DWH["BI_L1_DWH"]
        DP[("dbo.DimProduct")]
        DC[("dbo.DimClient")]
        FS[("dbo.FactSalesInvoice")]
        DVP["dbo.vwDimProduct"]
        DVC["dbo.vwDimClient"]
        DVF["dbo.vwFactSalesInvoice"]
        DP --> DVP
        DC --> DVC
        FS --> DVF
    end

    SRC -->|"Incremental MERGE"| RAW
    VP -->|"Full MERGE"| DP
    VC -->|"Full MERGE"| DC
    VF -->|"Incremental MERGE"| FS
    DVP --> SM["SSAS Tabular<br/>DataModel"]
    DVC --> SM
    DVF --> SM
```

The Stage and DWH workers execute the data loads in SQL Server. A first run with a NULL watermark loads all available rows.

### Orchestration and control

```mermaid
flowchart LR
    MAIN["SSIS<br/>MAIN_JOB.dtsx"]

    subgraph STAGE_ETL["Stage load"]
        PS["SSIS<br/>ETL_STAGE.dtsx"]
        CS[("BI_CONTROL.dbo<br/>ETL_STAGE_CONFIG<br/>configuration and watermark")]
        WS["BI_CONTROL.dbo<br/>sp_Run_ETL_Stage"]
        LS[("BI_CONTROL.dbo<br/>ETL_STAGE_LOG")]

        PS -->|"Read enabled configurations"| CS
        PS -->|"Execute per configuration"| WS
        WS -->|"Read and update"| CS
        WS -->|"Record attempts"| LS
        PS -->|"Read failed status"| LS
    end

    subgraph DWH_ETL["DWH load"]
        PD["SSIS<br/>ETL_DWH.dtsx"]
        CD[("BI_CONTROL.dbo<br/>ETL_DWH_CONFIG<br/>configuration and watermark")]
        WD["BI_CONTROL.dbo<br/>sp_Run_ETL_DWH"]
        LD[("BI_CONTROL.dbo<br/>ETL_DWH_LOG")]

        PD -->|"Read enabled configurations"| CD
        PD -->|"Execute per configuration"| WD
        WD -->|"Read and update"| CD
        WD -->|"Record attempts"| LD
        PD -->|"Read failed status"| LD
    end

    PM["SSIS<br/>ETL_DATA_MODEL.dtsx"]
    SM["SSAS Tabular<br/>DataModel"]

    MAIN -->|"1. Execute"| PS
    MAIN -->|"2. Execute"| PD
    MAIN -->|"3. Execute"| PM
    PM -->|"Automatic refresh"| SM
```

`MAIN_JOB.dtsx` runs the Stage, DWH, and model packages in that order using success precedence constraints. The Stage worker task forces its result to success; `COMPLETED_WITH_ERRORS` is an in-package variable derived from failed log entries and is not checked by the main package.

## Current scope

- `ERP_SOURCE`: synthetic retail ERP tables for customers, products, stores, purchasing, sales, invoices, and inventory movements.
- `BI_L0_STAGE.stg`: schema-compatible replicas of the ERP tables, retaining source `RECID` values, plus three integration views.
- `BI_CONTROL`: table-level ingestion configuration and run logs.
- `BI_L1_DWH`: materialized product and client dimensions, a sales invoice fact, and reporting views.
- `ssis`: a main orchestration package and packages for Stage ingestion, DWH loads, and model refresh.
- `ssas/DataModel`: an Analysis Services tabular model sourced from the DWH reporting views.

Source and Stage table names use uppercase with underscores. Stage view output aliases use PascalCase; DWH reporting views use spaced, title-cased names. ERP business keys are the primary keys; `RECID` is a unique technical identifier, not the business key. The ERP and Stage schemas do not declare foreign keys.

## Prerequisites

- SQL Server 2025 Developer on one instance, with permission to create databases and objects.
- Visual Studio 2026 with a compatible SQL Server Integration Services Projects extension.
- SQL Server Analysis Services in Tabular mode and a compatible Analysis Services Projects extension for Visual Studio.
- The Microsoft OLE DB Driver for SQL Server (`MSOLEDBSQL`) on the package design/run host.

The SQL setup scripts initialize the databases in the order below. Script 02 generates an additional batch on each execution.

## SQL setup

Run these scripts in SQL Server Management Studio, in order:

1. `sql/00_create_databases.sql`
2. `sql/01_create_erp_source_tables.sql`
3. `sql/02_populate_erp_source_tables.sql`
4. `sql/03_create_stage_tables_from_erp_source_tables.sql`
5. `sql/04_create_stage_views.sql`
6. `sql/05_create_dwh_tables_from_stage_views.sql`
7. `sql/06_create_dwh_views.sql`
8. `sql/07_create_control_tables.sql`
9. `sql/08_populate_control_tables.sql`
10. `sql/09_create_stored_procedure_ingestion_dwh.sql`
11. `sql/10_create_stored_procedure_ingestion_stage.sql`
12. `sql/99_add_extended_properties.sql`

Script `02_populate_erp_source_tables.sql` appends a random batch on each execution, including when the ERP tables are empty. The `@NUMBER_OF_FLOWS`, `@FROM_DATE`, and `@TO_DATE` variables define the batch size and date range. The script creates active master data when needed and otherwise uses existing active vendors, customers, products, stores, and warehouses. It selects up to three distinct products per flow and returns the numbers of flows, document headers, lines, and movements generated.

## Stage ingestion

`BI_CONTROL.dbo.sp_Run_ETL_Stage` handles one configured source table. It executes the configured SELECT, performs a `MERGE` into the corresponding Stage table using the configured business key, records the run outcome and row counts, and advances the watermark only after a successful load.

An application lock prevents concurrent runs of the same ingestion configuration. A conflicting attempt is logged as failed without changing the state of the active run; different configurations can run concurrently. Because the ingestion log's primary key includes a `DATETIME` start time, its recorded `STARTED_AT` is advanced when necessary to distinguish simultaneous attempts; the watermark still uses the actual run start.

`MODIFIED_AT` represents the UTC time of each source change, including logical deletion. The watermark is the UTC start time of the last successful ingestion. A NULL watermark performs a full load; otherwise the next query inclusively rereads from midnight on the day before the saved watermark. Rows physically removed from a source table are not deleted from Stage.

`QUERY` contains the configured SQL extraction statement. It returns the target columns and uses the `@WATERMARK_FROM` parameter.

## Stage views

`sql/04_create_stage_views.sql` creates:

- `BI_L0_STAGE.stg.vwDimProduct`: product attributes, with `ProductKey` equal to the `ProductCode` business key.
- `BI_L0_STAGE.stg.vwDimClient`: customer attributes, with `ClientKey` equal to the `CustomerCode` business key.
- `BI_L0_STAGE.stg.vwFactSalesInvoice`: one row per invoice line, keyed by `(SalesInvoiceNumber, SalesInvoiceLineNumber)`. It exposes line-level measures rather than repeating invoice-header totals.

The fact view's `SourceModifiedAt` is the latest modification timestamp from the invoice line and its header. `IsInvoiceHeaderMissing` exposes orphan invoice lines for validation instead of dropping them in an inner join. Logical deletion flags are retained in the views.

`sql/99_add_extended_properties.sql` adds or updates Italian `MS_Description` properties for ERP, Stage and Control objects, the Stage and DWH views, and the Stage worker procedure.

## DWH loads

`BI_CONTROL.dbo.ETL_DWH_CONFIG` and `ETL_DWH_LOG` are separate from the Stage ingestion configuration and log. `sp_Run_ETL_DWH` reads each enabled configuration and synchronizes the configured Stage view into `BI_L1_DWH`.

`DimProduct` and `DimClient` are full reads with inserts and updates; rows no longer present in the view are retained. `FactSalesInvoice` is incrementally inserted or updated using `(SalesInvoiceNumber, SalesInvoiceLineNumber)` and `SourceModifiedAt`. Logical deletions and invoice lines without a header are retained; header attributes can be NULL. No dimension foreign keys are enforced.

The fact's NULL watermark loads all rows. Subsequent runs reread inclusively from midnight on the day before the last successful run's UTC start time, as in Stage. The fact load and watermark update commit together; failures leave the watermark unchanged. An application lock prevents concurrent runs of the same configured DWH load.

`ETL_DWH.dtsx` processes enabled configurations in order and stops on a failed load.

## DWH reporting views

`sql/06_create_dwh_views.sql` creates `BI_L1_DWH.dbo.vwDimProduct`, `dbo.vwDimClient`, and `dbo.vwFactSalesInvoice` over the corresponding DWH tables. They expose all table columns without filtering, using report-friendly names such as `Product Key` and `Sales Invoice Number`.

## Semantic model

The SSAS tabular project imports the DWH views into `Client`, `Product`, and `Sales Invoice` tables. The fact table relates to the dimensions through `Client Key` and `Product Key`. See [the SSAS setup notes](ssas/README.md) for the model and deployment configuration.

`ETL_DATA_MODEL.dtsx` connects to the `DataModel` Analysis Services database and submits an `automatic` refresh. This is separate from the SSAS project's Development deployment setting, which specifies `Full` processing.

## SSIS configuration

Open `ssis/DataWarehousePlatform.dtproj` in Visual Studio. The SQL packages use Windows integrated authentication and a local connection to `BI_CONTROL`; the model-processing package connects to Analysis Services on `localhost`. See [the SSIS setup notes](ssis/README.md) for package configuration.
