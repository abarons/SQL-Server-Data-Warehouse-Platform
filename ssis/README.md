# SSIS ingestion master

This SSIS project targets SQL Server 2025. Open `DataWarehousePlatform.dtproj` in Visual Studio 2026 with the SQL Server Integration Services Projects 2022+ extension.

## Package flow

`Master.dtsx` loads the enabled configuration keys from `ETL_CONTROL.dbo.ETL_INGESTION_CONFIG`, ordered by `EXECUTION_ORDER` (then `RECID` for deterministic ties), into an object variable. A Foreach ADO Loop maps each row's `SOURCE_DATABASE`, `SOURCE_SCHEMA`, and `SOURCE_TABLE` to variables and runs the same `sp_Run_ETL_Ingestion` Execute SQL Task for each item. It passes the package execution instance GUID as `MASTER_RUN_ID`. The worker task is configured with `ForceExecutionResult=Success` so an individual worker error can be recorded in `ETL_INGESTION_LOG` and handled by the final status check.

After the loop, the `Read failed ingestion status` task checks `ETL_INGESTION_LOG` for failed rows with that run ID and sets `User::HasFailedLog`. `User::COMPLETED_WITH_ERRORS` reflects that worker-log result; it is an in-package status value, not a SQL-side package-run record. A package-level connection or control-flow failure remains a package failure and is not represented by this variable.

## Setup and deployment

1. Install the SSIS Projects extension compatible with Visual Studio 2026 and use its SSIS designer to open and validate the project.
2. Set the package parameter `ControlDbConnectionString` for the target environment. The included default is a local SQL Server connection using Windows integrated authentication; it contains no username/password. The local example trusts the server certificate and must not be used as-is for a shared or production environment. Use a trusted certificate and configure environment-specific settings through the SSIS Catalog/environment or another approved secret mechanism. Never commit credentials. Ensure the Microsoft OLE DB Driver for SQL Server (`MSOLEDBSQL`) is present on the design/run host.
3. Deploy the project to the SSIS Catalog and run `Master.dtsx`. The Control database must already contain `dbo.ETL_INGESTION_CONFIG`, `dbo.ETL_INGESTION_LOG`, and `dbo.sp_Run_ETL_Ingestion` with the contract used by this package:
   - Config query columns: `SOURCE_DATABASE`, `SOURCE_SCHEMA`, `SOURCE_TABLE`, `IS_ENABLED`, `EXECUTION_ORDER`, `RECID`.
   - Worker arguments: `SOURCE_DATABASE`, `SOURCE_SCHEMA`, `SOURCE_TABLE`, `MASTER_RUN_ID`.

## Validation and limitations

Before deployment, validate the package in the SSIS designer. Confirm the Execute SQL Task result/parameter bindings, the final failed-log query, Foreach ADO variable mappings, and failure continuation behavior on the target SSIS runtime. A package-level load or control-flow failure remains a package failure. The project creates only the Master orchestrator; it does not create SQL objects, worker packages, DWH models, or Power BI artifacts.
