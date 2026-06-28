@echo off
rem ---------------------------------------------------------------
rem 0) Ensure SQL Server Express is running
rem ---------------------------------------------------------------
rem (No action needed – assume .\SQLEXPRESS is available)

rem ---------------------------------------------------------------
rem 1) Create source database (EntrepriseDB) and tables
rem ---------------------------------------------------------------
sqlcmd -S .\SQLEXPRESS -i CreateSourceDB.sql

rem ---------------------------------------------------------------
rem 2) Create data warehouse (EnterpriseDW) and its schema
rem ---------------------------------------------------------------
rem sqlcmd -S .\SQLEXPRESS -i CreateDW.sql

rem ---------------------------------------------------------------
rem 3) Restore NuGet packages
rem ---------------------------------------------------------------
dotnet restore EnterpriseAnalyticsSolution\EnterpriseAnalytics.sln

rem ---------------------------------------------------------------
rem 4) Build solution (Debug)
rem ---------------------------------------------------------------
"C:\Program Files\Microsoft Visual Studio\2022\Professional\MSBuild\Current\Bin\MSBuild.exe" EnterpriseAnalyticsSolution\EnterpriseAnalytics.sln /p:Configuration=Debug

rem ---------------------------------------------------------------
rem 5) Run ETL (populates DW and shows MDX demo)
rem ---------------------------------------------------------------
cd EnterpriseAnalyticsSolution\EnterpriseAnalytics.ETL\bin\Debug
EnterpriseAnalytics.ETL.exe
cd ..\..\..\..

rem ---------------------------------------------------------------
rem 6) Run demo SSIS package (inserts a test row into fact_Sales)
rem ---------------------------------------------------------------
rem cd EnterpriseAnalyticsSolution\EnterpriseAnalytics.SSIS\bin\Debug
dtexec /FILE "Packages\DemoLoad.dtsx"
cd ..\..\..\..

rem ---------------------------------------------------------------
rem 7) Launch the MVC Dashboard (opens in default browser)
rem ---------------------------------------------------------------
rem start "" "C:\Program Files (x86)\Microsoft Visual Studio\2022\Professional\Common7\IDE\devenv.exe" EnterpriseAnalyticsSolution\EnterpriseAnalytics.Dashboard\EnterpriseAnalytics.Dashboard.csproj
