# On-Premises Microsoft Data Platform Demo

A synthetic Microsoft on-premises data platform built around SQL Server 2025. The project includes a retail ERP source, a staging layer, ETL control metadata, three staging views, and a dimensional warehouse.

All business data in the scripts is fictional. Setup scripts are source artifacts: they do not connect to a server, deploy packages, or publish anything automatically.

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
    end

    SRC -->|"Incremental MERGE"| RAW
    VP -->|"Full MERGE"| DP
    VC -->|"Full MERGE"| DC
    VF -->|"Incremental MERGE"| FS
```

The Stage and DWH workers execute the data loads in SQL Server. A first run with a NULL watermark loads all available rows.

### Orchestration and control

```mermaid
flowchart LR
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
```

Each failed-status query runs after its package's loop completes successfully. Run the DWH package after all Stage loads have completed successfully. The packages are independent; execution order is not enforced automatically.

## Current scope

- `ERP_SOURCE`: synthetic retail ERP tables for customers, products, stores, purchasing, sales, invoices, and inventory movements.
- `BI_L0_STAGE.stg`: schema-compatible replicas of the ERP tables, retaining source `RECID` values, plus three integration views.
- `BI_CONTROL`: table-level ingestion configuration and run logs.
- `BI_L1_DWH`: materialized product and client dimensions and a sales invoice fact.
- `ssis`: separate SSIS packages for Stage ingestion and DWH loads.

Source and Stage table names use uppercase with underscores. View output aliases use PascalCase. ERP business keys are the primary keys; `RECID` is a unique technical identifier, not the business key. The ERP and Stage schemas do not declare foreign keys.

## Prerequisites

- SQL Server 2025 Developer on one instance, with permission to create databases and objects.
- Visual Studio 2026 with a compatible SQL Server Integration Services Projects extension.
- The Microsoft OLE DB Driver for SQL Server (`MSOLEDBSQL`) on the package design/run host.

The SQL setup scripts are intended for a fresh demo instance and must initially be run in the order below. Most object-creation scripts are not reset or migration scripts. Script 02 can be rerun to generate additional data.

## SQL setup

Run these scripts in SQL Server Management Studio, in order:

1. `sql/00_create_databases.sql`
2. `sql/01_create_erp_source_tables.sql`
3. `sql/02_populate_erp_source_tables.sql`
4. `sql/03_create_stage_tables_from_erp_source_tables.sql`
5. `sql/04_create_stage_views.sql`
6. `sql/05_create_dwh_tables_from_stage_views.sql`
7. `sql/06_create_control_tables.sql`
8. `sql/07_populate_control_tables.sql`
9. `sql/08_create_stored_procedure_ingestion_stage.sql`
10. `sql/09_create_stored_procedure_ingestion_dwh.sql`
11. `sql/99_add_extended_properties.sql`

Script `02_populate_erp_source_tables.sql` directly appends a new random batch on each execution, including when the ERP tables are empty. The database and tables must exist, but no seed-data script is required. Edit `@NUMBER_OF_FLOWS`, `@FROM_DATE`, and `@TO_DATE` at the top of the script to change its settings. It creates active master data when needed and otherwise uses existing active vendors, customers, products, stores, and warehouses. It selects up to three distinct products per flow and returns the numbers of flows, document headers, lines, and movements actually generated; concurrent changes to master data can affect those counts. Each execution creates a new batch and is intentionally not idempotent.

## Stage ingestion

`BI_CONTROL.dbo.sp_Run_ETL_Stage` handles one configured source table. It executes the configured SELECT, performs a `MERGE` into the corresponding Stage table using the configured business key, records the run outcome and row counts, and advances the watermark only after a successful load.

An application lock prevents concurrent runs of the same ingestion configuration. A conflicting attempt is logged as failed without changing the state of the active run; different configurations can run concurrently. Because the ingestion log's primary key includes a `DATETIME` start time, its recorded `STARTED_AT` is advanced when necessary to distinguish simultaneous attempts; the watermark still uses the actual run start.

`MODIFIED_AT` is UTC and must be updated for every source change, including logical deletion. The watermark is the UTC start time of the last successful ingestion. A NULL watermark performs a full load; otherwise the next query inclusively rereads from midnight on the day before the saved watermark. Rows physically removed from a source table are not deleted from Stage.

`QUERY` is executable SQL stored in ETL configuration. It is trusted configuration and must only be modified by a trusted administrator. It must return the target columns and use the `@WATERMARK_FROM` parameter.

## Stage views

`sql/04_create_stage_views.sql` creates:

- `BI_L0_STAGE.stg.vwDimProduct`: product attributes, with `ProductKey` equal to the `ProductCode` business key.
- `BI_L0_STAGE.stg.vwDimClient`: customer attributes, with `ClientKey` equal to the `CustomerCode` business key.
- `BI_L0_STAGE.stg.vwFactSalesInvoice`: one row per invoice line, keyed by `(SalesInvoiceNumber, SalesInvoiceLineNumber)`. It exposes line-level measures rather than repeating invoice-header totals.

The fact view's `SourceModifiedAt` is the latest modification timestamp from the invoice line and its header. `IsInvoiceHeaderMissing` exposes orphan invoice lines for validation instead of dropping them in an inner join. Logical deletion flags are retained in the views.

`sql/99_add_extended_properties.sql` adds or updates Italian `MS_Description` properties for ERP, Stage and Control objects, the Stage views, and the Stage worker procedure. Run it last; it checks coverage for the objects in its dictionaries. DWH tables and the DWH worker are not covered by this script.

## DWH loads

`BI_CONTROL.dbo.ETL_DWH_CONFIG` and `ETL_DWH_LOG` are separate from the Stage ingestion configuration and log. `sp_Run_ETL_DWH` reads each enabled configuration and synchronizes the configured Stage view into `BI_L1_DWH`; the SQL in `QUERY` is trusted configuration and must only be modified by a trusted administrator.

`DimProduct` and `DimClient` are full reads with inserts and updates; rows no longer present in the view are retained. `FactSalesInvoice` is incrementally inserted or updated using `(SalesInvoiceNumber, SalesInvoiceLineNumber)` and `SourceModifiedAt`. Logical deletions and invoice lines without a header are retained; header attributes can be NULL. No dimension foreign keys are enforced.

The fact's NULL watermark loads all rows. Subsequent runs reread inclusively from midnight on the day before the last successful run's UTC start time, as in Stage. This assumes ERP modification timestamps are updated correctly and changes reach Stage within the reread window. The fact load and watermark update commit together; failures leave the watermark unchanged. An application lock prevents concurrent runs of the same configured DWH load.

Run `ETL_DWH.dtsx` only after all Stage loads have completed successfully. It processes enabled configurations in order and stops on a failed load. There is no automatic coordination between the two packages; do not run Stage concurrently with DWH.

## SSIS and local configuration

Open `ssis/DataWarehousePlatform.dtproj` in Visual Studio and follow [the SSIS setup notes](ssis/README.md). The checked-in connection string is a local-development example using Windows integrated authentication; it contains no username or password. It also trusts the local SQL Server certificate, which is only suitable for a local demo. For shared or production environments, use a trusted certificate and provide environment-specific connection settings through an approved secret mechanism; do not commit credentials.

The repository `.gitignore` excludes Visual Studio state, user-specific files, build output, and `.ispac` deployment packages.

## Testing

The repository does not include an automated SQL test suite. Validate the setup scripts against a disposable SQL Server instance and validate the SSIS project in Visual Studio before deployment.
