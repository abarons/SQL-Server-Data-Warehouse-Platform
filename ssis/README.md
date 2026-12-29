# SSIS packages

This SSIS project targets SQL Server 2025. Open `DataWarehousePlatform.dtproj` in Visual Studio 2026 with the SQL Server Integration Services Projects 2022+ extension.

## Orchestration

`MAIN_JOB.dtsx` executes the following packages in order using success precedence constraints:

1. `ETL_STAGE.dtsx`
2. `ETL_DWH.dtsx`
3. `ETL_DATA_MODEL.dtsx`

The packages can also be run independently.

## Stage and DWH loads

`ETL_STAGE.dtsx` reads enabled configurations from `BI_CONTROL.dbo.ETL_STAGE_CONFIG`, ordered by `EXECUTION_ORDER` and `RECID`. A Foreach ADO Loop calls `BI_CONTROL.dbo.sp_Run_ETL_Stage` for each source table. `ETL_DWH.dtsx` uses the same pattern with `ETL_DWH_CONFIG` and `sp_Run_ETL_DWH`.

Both workers receive `SOURCE_DATABASE`, `SOURCE_SCHEMA`, `SOURCE_TABLE`, and the package execution GUID as `SSIS_RUN_ID`. Their load attempts are recorded in `ETL_STAGE_LOG` and `ETL_DWH_LOG`, respectively.

The Stage worker task uses `ForceExecutionResult=Success`. After the loop, the package reads failed log entries for its run and exposes the result through `User::COMPLETED_WITH_ERRORS`, an in-package variable not checked by `MAIN_JOB.dtsx`. Errors occurring before a log entry is created are not reflected in the variable.

The DWH worker task fails on an error, preventing subsequent DWH loads from starting. Its failed-log status task runs after the loop completes successfully.

## Model refresh

`ETL_DATA_MODEL.dtsx` uses an Analysis Services Processing Task to submit an `automatic` refresh of the `DataModel` database. Its connection manager targets Analysis Services on `localhost` with Windows integrated authentication. For model configuration and deployment, see [the SSAS setup notes](../ssas/README.md).

## Setup and deployment

1. Create the SQL objects and deploy the Analysis Services model.
2. Set `ControlDbConnectionString` separately for the Stage and DWH packages. The defaults use Windows integrated authentication and trust the local SQL Server certificate.
3. Configure the Analysis Services connection in `ETL_DATA_MODEL.dtsx` for the target server and database. The execution identity must be able to process the model.
4. Ensure the Microsoft OLE DB Driver for SQL Server (`MSOLEDBSQL`) and the Analysis Services provider (`MSOLAP`) are available on the execution host.
5. Deploy the SSIS project and run `MAIN_JOB.dtsx`.
