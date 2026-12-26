# On-Premises Microsoft Data Platform Demo

A synthetic Microsoft on-premises data platform demo built around SQL Server 2025. The current implementation covers a retail ERP source, its raw Landing replica, ETL control metadata, and three business-oriented Landing views. The dimensional warehouse and semantic model are not implemented yet.

All business data in the scripts is fictional. Setup scripts are source artifacts: they do not connect to a server, deploy packages, or publish anything automatically.

## Architecture

```mermaid
flowchart LR
    subgraph SQL["SQL Server 2025"]
        SRC[("ERP_SOURCE<br/>Synthetic retail ERP")]
        subgraph LAND["ERP_LANDING"]
            RAW[("Raw ERP table replicas")]
            VIEWS["vwDimProduct<br/>vwDimClient<br/>vwFactSalesInvoice"]
            RAW --> VIEWS
        end
        CTRL[("ETL_CONTROL<br/>Configuration, watermarks, logs")]
    end

    SSIS["SSIS Master.dtsx"]
    SRC -->|"Configured table extraction"| SSIS
    CTRL <-->|"Configuration and run metadata"| SSIS
    SSIS -->|"Business-key MERGE"| RAW

    VIEWS -. "WIP" .-> DWH[("ERP_DWH<br/>Dimensions and facts")]
    DWH -. "WIP" .-> SSAS["SSAS Tabular"]
    SSAS -. "Planned" .-> PBI["Power BI"]
```

Solid arrows are the implemented source-to-Landing flow. Dashed arrows are future work. The current Master package orchestrates table-by-table ingestion; the Landing views provide a SQL interface for the next transformation layer.

## Current scope

- `ERP_SOURCE`: synthetic retail ERP tables for customers, products, stores, purchasing, sales, invoices, and inventory movements.
- `ERP_LANDING`: schema-compatible replicas of the ERP tables, retaining source `RECID` values, plus three integration views.
- `ETL_CONTROL`: table-level ingestion configuration and run logs.
- `ssis`: an SSIS Master package that enumerates enabled ingestion configurations and invokes the SQL worker.

Source and Landing table names use uppercase with underscores. View output aliases use PascalCase. ERP business keys are the primary keys; `RECID` is a unique technical identifier, not the business key. The ERP and Landing schemas intentionally do not declare foreign keys.

## Prerequisites

- SQL Server 2025 Developer on one instance, with permission to create databases and objects.
- Visual Studio 2026 with a compatible SQL Server Integration Services Projects extension.
- The Microsoft OLE DB Driver for SQL Server (`MSOLEDBSQL`) on the package design/run host.

The SQL setup scripts are intended for a fresh demo instance and must be run once in the order below. Most object-creation scripts are not reset or migration scripts; do not rerun them over an existing installation unless you understand their effects.

## SQL setup

Run these scripts in SQL Server Management Studio, in order:

1. `sql/00_create_databases.sql`
2. `sql/01_create_erp_source.sql`
3. `sql/02_seed_erp_demo_data.sql`
4. `sql/02_generate_larger_demo_data.sql`
5. `sql/03_create_landing_from_source.sql`
6. `sql/04_create_control_database.sql`
7. `sql/05_seed_ingestion_config.sql`
8. `sql/06_create_ingestion_worker.sql`
9. `sql/07_create_random_data_generator.sql`
10. `sql/08_create_landing_views.sql`
11. `sql/99_add_extended_properties.sql`

The deterministic seed and bulk-data scripts produce 300 purchase and 300 sales document flows, three lines per generated order, about 200 customers, 120 products, 25 vendors, 10 stores/warehouses, and roughly 1,800 product ledger entries. Re-running the bulk-data script does not duplicate its business keys.

For additional data, `ERP_SOURCE.dbo.sp_Generate_Random_Retail_Transactions` appends a new random batch using existing active vendors, customers, products, stores, and warehouses. Each flow has three distinct products, linked purchase and sales documents, reconciled line/header amounts, and matching positive/negative inventory movements. Each call creates a new batch and is intentionally not idempotent. Example:

```sql
EXEC ERP_SOURCE.dbo.sp_Generate_Random_Retail_Transactions
    @NUMBER_OF_FLOWS = 100,
    @FROM_DATE = '2026-01-01',
    @TO_DATE = '2026-12-01';
```

## Landing ingestion

`ETL_CONTROL.dbo.sp_Run_ETL_Ingestion` handles one configured source table. It executes the configured SELECT, performs a `MERGE` into the corresponding Landing table using the configured business key, records the run outcome and row counts, and advances the watermark only after a successful load.

`MODIFIED_AT` is UTC and must be updated for every source change, including logical deletion. The watermark is the UTC start time of the last successful ingestion. A NULL watermark performs a full load; otherwise the next query inclusively rereads from midnight on the day before the saved watermark. Rows physically removed from a source table are not deleted from Landing.

`QUERY` is executable SQL stored in ETL configuration. It is trusted configuration and must only be modified by a trusted administrator. It must return the target columns and use the `@WATERMARK_FROM` parameter.

## Landing views

`sql/08_create_landing_views.sql` creates:

- `ERP_LANDING.dbo.vwDimProduct`: product attributes, with `ProductKey` equal to the `ProductCode` business key.
- `ERP_LANDING.dbo.vwDimClient`: customer attributes, with `ClientKey` equal to the `CustomerCode` business key.
- `ERP_LANDING.dbo.vwFactSalesInvoice`: one row per invoice line, keyed by `(SalesInvoiceNumber, SalesInvoiceLineNumber)`. It exposes line-level measures rather than repeating invoice-header totals.

The fact view's `SourceModifiedAt` is the latest modification timestamp from the invoice line and its header. `IsInvoiceHeaderMissing` exposes orphan invoice lines for validation instead of dropping them in an inner join. Logical deletion flags are retained in the views.

`sql/99_add_extended_properties.sql` adds or updates Italian `MS_Description` properties for the databases, schemas, tables, columns, views, view columns, constraints, indexes, stored procedures, and procedure parameters. Run it last; it checks that the current documented tables, columns, views, and procedure parameters are covered.

## Work in progress

- **DWH (WIP):** create `ERP_DWH`, persistent dimensions and facts, DWH-specific ETL configuration/logging in `ETL_CONTROL`, and full/incremental SQL loads from the Landing views.
- **SSAS Tabular (WIP):** build and process the semantic model on top of the dimensional warehouse.
- **Power BI (planned):** connect reports to the Tabular model after it is available.

These components are not part of the current setup scripts or SSIS package.

## SSIS and local configuration

Open `ssis/DataWarehousePlatform.dtproj` in Visual Studio and follow [the SSIS setup notes](ssis/README.md). The checked-in connection string is a local-development example using Windows integrated authentication; it contains no username or password. It also trusts the local SQL Server certificate, which is only suitable for a local demo. For shared or production environments, use a trusted certificate and provide environment-specific connection settings through an approved secret mechanism; do not commit credentials.

The repository `.gitignore` excludes Visual Studio state, user-specific files, build output, and `.ispac` deployment packages.

## Testing

The repository does not include an automated SQL test suite. Validate the setup scripts against a disposable SQL Server instance and validate the SSIS project in Visual Studio before deployment.
