# SSIS Stage and DWH packages

This SSIS project targets SQL Server 2025. Open `DataWarehousePlatform.dtproj` in Visual Studio 2026 with the SQL Server Integration Services Projects 2022+ extension.

## Package flow

`ETL_STAGE.dtsx` loads enabled configuration keys from `BI_CONTROL.dbo.ETL_STAGE_CONFIG`, ordered by `EXECUTION_ORDER` and then `RECID`, into an object variable. A Foreach ADO Loop maps each row's `SOURCE_DATABASE`, `SOURCE_SCHEMA`, and `SOURCE_TABLE` to variables and calls `BI_CONTROL.dbo.sp_Run_ETL_Stage` for each item. It passes the package execution instance GUID as `SSIS_RUN_ID`. The worker task uses `ForceExecutionResult=Success`.

After the loop, `Read failed stage status` checks `ETL_STAGE_LOG` for failed rows with that run ID and sets `User::HasFailedLog`. `User::COMPLETED_WITH_ERRORS` reflects that worker-log result; it is an in-package variable, not a SQL-side package-run record. Errors occurring before a worker log entry is created are not represented in this variable. Check the SSIS execution messages and verify that each expected Stage configuration has a completed log entry for the run before starting DWH.

`ETL_DWH.dtsx` independently reads enabled rows from `BI_CONTROL.dbo.ETL_DWH_CONFIG` in the same order and calls `BI_CONTROL.dbo.sp_Run_ETL_DWH` for each one. Its worker task fails on an error, preventing later DWH loads from starting. The worker records load attempts in `ETL_DWH_LOG` once it has identified the configuration.

Run the DWH package only after the Stage package and its worker loads have completed successfully; these separate packages do not coordinate or check each other's status. Do not run Stage concurrently with DWH.

## Setup and deployment

1. Install the SSIS Projects extension compatible with Visual Studio 2026 and use its SSIS designer to open and validate the project.
2. Set the package parameter `ControlDbConnectionString` for the target environment. The included default is a local SQL Server connection using Windows integrated authentication; it contains no username/password. The local example trusts the server certificate and must not be used as-is for a shared or production environment. Use a trusted certificate and configure environment-specific settings through the SSIS Catalog/environment or another approved secret mechanism. Never commit credentials. Ensure the Microsoft OLE DB Driver for SQL Server (`MSOLEDBSQL`) is present on the design/run host.
3. Deploy the project to the SSIS Catalog and run `ETL_STAGE.dtsx`. The Control database must already contain `dbo.ETL_STAGE_CONFIG`, `dbo.ETL_STAGE_LOG`, and `dbo.sp_Run_ETL_Stage` with the contract used by this package:
   - Config query columns: `SOURCE_DATABASE`, `SOURCE_SCHEMA`, `SOURCE_TABLE`, `IS_ENABLED`, `EXECUTION_ORDER`, `RECID`.
   - Worker arguments: `SOURCE_DATABASE`, `SOURCE_SCHEMA`, `SOURCE_TABLE`, `SSIS_RUN_ID`.
4. Once Stage succeeds, run `ETL_DWH.dtsx` with its own `ControlDbConnectionString` parameter. The DWH setup scripts must already have created `BI_L1_DWH`, `dbo.ETL_DWH_CONFIG`, `dbo.ETL_DWH_LOG`, and `dbo.sp_Run_ETL_DWH`. The DWH worker accepts the same four arguments as the Stage worker.

## Validation and limitations

Before deployment, validate both packages in the SSIS designer. Confirm the Execute SQL Task result/parameter bindings, failed-log queries, Foreach ADO variable mappings, and failure behavior on the target SSIS runtime. A package-level load or control-flow failure remains a package failure. The SSIS project does not create SQL objects or Power BI artifacts.
