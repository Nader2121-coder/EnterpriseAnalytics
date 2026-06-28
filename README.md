# EnterpriseAnalytics Solution

## Overview
Full analytics stack built on .NET Framework 4.8, SQL Server 2019 Express, and SSIS 2019.

## Projects
- EnterpriseAnalytics.Core – domain entities and interfaces.
- EnterpriseAnalytics.Data – EF6 data access, repository, unit of work.
- EnterpriseAnalytics.ETL – console ETL engine (placeholder).
- EnterpriseAnalytics.SSIS – SSDT Integration Services project targeting SQL Server 2019.
- EnterpriseAnalytics.OLAP – SSAS project placeholder.
- EnterpriseAnalytics.Dashboard – ASP.NET MVC 5 web dashboard.
- EnterpriseAnalytics.Tests – MSTest unit tests.

## Prerequisites
- Visual Studio 2022 Professional with SSDT installed.
- SQL Server 2019 Express (.\\SQLEXPRESS).
- .NET Framework 4.8.
- NuGet packages (EntityFramework, log4net, Moq) will be restored by Visual Studio.

## Build
Open EnterpriseAnalytics.sln in Visual Studio and build the solution.

## Deploy
- Deploy the SSIS project to SSISDB on the local SQL Server instance.
- Deploy the Dashboard web application to IIS (AppPool .NET CLR v4.0).
- Run EF migrations to create the data warehouse schema.
