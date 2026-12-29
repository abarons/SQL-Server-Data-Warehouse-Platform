# Analysis Services tabular model

The `DataModel` project defines a SQL Server Analysis Services tabular model with compatibility level 1700 and culture `it-IT`.

## Model

The model uses the `BI_L1_DWH` reporting views as its source:

| Model table | SQL view |
| --- | --- |
| `Client` | `dbo.vwDimClient` |
| `Product` | `dbo.vwDimProduct` |
| `Sales Invoice` | `dbo.vwFactSalesInvoice` |

Each table has a Power Query partition. `Sales Invoice` relates to `Client` through `Client Key` and to `Product` through `Product Key`; these two columns are hidden in the fact table. The model definition does not currently contain explicit measures.

## Configuration and deployment

Open `DataModel/DataModel.slnx` or `DataModel/DataModel.smproj` in Visual Studio with a compatible Analysis Services Projects extension. Create the DWH tables and views before deploying and processing the model.

The Development configuration targets the Analysis Services database `DataModel` on `localhost`, with in-memory storage and `Full` processing at deployment. The model's SQL source targets `BI_L1_DWH` on `localhost` using Windows authentication; its connection configuration has encryption disabled.

The SSIS package `ETL_DATA_MODEL.dtsx` connects separately to `DataModel` on `localhost` using Windows integrated authentication. Its Analysis Services Processing Task submits an `automatic` refresh of the database; it does not explicitly request `Full` processing. `MAIN_JOB.dtsx` invokes this package after its DWH package task succeeds.

The execution identity must be able to process the Analysis Services database, and the model's data-source identity must be able to read the DWH views.
