/*
   ExtendDW.sql
   ─────────────────────────────────────────────────────────────
   Extends EnterpriseDW with:
     1. Additional staging tables  (Region, Inventory, Employee)
     2. Helper logging procedures  (usp_LogStart, usp_LogEnd)
     3. ETL stored procedures      (one per dimension / fact)
     4. Reporting views            (rpt schema)

   Server  : .\SQLEXPRESS
   Source  : EntrepriseDB  (DO NOT MODIFY)
   Target  : EnterpriseDW
   Collation Fix: Handles collation mismatch between SQL_Latin1_General_CP1_CI_AS (Source) and French_CI_AS (Target)
   ─────────────────────────────────────────────────────────────
*/
USE EnterpriseDW;
GO

-- ============================================================
-- 0. SCHEMAS
-- ============================================================
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'rpt')
    EXEC('CREATE SCHEMA rpt');
GO

-- ============================================================
-- 1. STAGING TABLES
-- ============================================================

-- staging.Region
IF OBJECT_ID('staging.Region','U') IS NULL
    CREATE TABLE staging.Region (
        RegionName  NVARCHAR(200) COLLATE French_CI_AS NOT NULL PRIMARY KEY,
        City        NVARCHAR(200) COLLATE French_CI_AS NULL,
        Country     NVARCHAR(100) COLLATE French_CI_AS NULL
    );
GO

-- staging.Inventory
IF OBJECT_ID('staging.Inventory','U') IS NULL
    CREATE TABLE staging.Inventory (
        ProductID         INT  NOT NULL,
        LocationID        INT  NULL,
        DateKey           INT  NOT NULL,
        QuantityOnHand    INT  NOT NULL DEFAULT 0,
        QuantityReserved  INT  NOT NULL DEFAULT 0
    );
GO

-- staging.Employee
IF OBJECT_ID('staging.Employee','U') IS NULL
    CREATE TABLE staging.Employee (
        EmployeeID   INT           NOT NULL PRIMARY KEY,
        Name         NVARCHAR(200) COLLATE French_CI_AS NOT NULL,
        Department   NVARCHAR(100) COLLATE French_CI_AS NULL,
        ModifiedDate DATETIME      NULL
    );
GO

-- ============================================================
-- 2. HELPER LOGGING PROCEDURES
-- ============================================================
IF OBJECT_ID('etl.usp_LogStart','P') IS NOT NULL DROP PROCEDURE etl.usp_LogStart;
GO
CREATE PROCEDURE etl.usp_LogStart
    @JobName NVARCHAR(200),
    @JobId   INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO etl.JobLog (JobName, StartTime, [Status], RowsProcessed)
    VALUES (@JobName, GETDATE(), 'Running', 0);
    SET @JobId = SCOPE_IDENTITY();
END
GO

IF OBJECT_ID('etl.usp_LogEnd','P') IS NOT NULL DROP PROCEDURE etl.usp_LogEnd;
GO
CREATE PROCEDURE etl.usp_LogEnd
    @JobId         INT,
    @Status        NVARCHAR(50),
    @RowsProcessed INT           = 0,
    @ErrorMessage  NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE etl.JobLog
    SET EndTime       = GETDATE(),
        [Status]      = @Status,
        RowsProcessed = @RowsProcessed,
        ErrorMessage  = @ErrorMessage
    WHERE JobId = @JobId;
END
GO

-- ============================================================
-- 3. ETL STORED PROCEDURES
-- ============================================================

-- ── usp_LoadDimDate ──────────────────────────────────────────
IF OBJECT_ID('etl.usp_LoadDimDate','P') IS NOT NULL DROP PROCEDURE etl.usp_LoadDimDate;
GO
CREATE PROCEDURE etl.usp_LoadDimDate
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @JobId INT, @Rows INT = 0;
    EXEC etl.usp_LogStart 'LoadDimDate', @JobId OUTPUT;
    BEGIN TRY
        -- Insert every unique order date not yet in DimDate
        INSERT INTO dim.DimDate (DateKey, FullDate, [Year], [Quarter], [Month], [Day], IsWeekend)
        SELECT DISTINCT
            CONVERT(INT, CONVERT(VARCHAR(8), CAST(so.OrderDate AS DATE), 112)) AS DateKey,
            CAST(so.OrderDate AS DATE)                                          AS FullDate,
            YEAR(so.OrderDate)                                                  AS [Year],
            DATEPART(QUARTER, so.OrderDate)                                     AS [Quarter],
            MONTH(so.OrderDate)                                                 AS [Month],
            DAY(so.OrderDate)                                                   AS [Day],
            CASE WHEN DATEPART(WEEKDAY, so.OrderDate) IN (1,7) THEN 1 ELSE 0 END AS IsWeekend
        FROM EntrepriseDB.dbo.SalesOrders so
        WHERE so.OrderDate IS NOT NULL
          AND NOT EXISTS (
              SELECT 1 FROM dim.DimDate d
              WHERE d.DateKey = CONVERT(INT, CONVERT(VARCHAR(8), CAST(so.OrderDate AS DATE), 112))
          );
        SET @Rows = @@ROWCOUNT;

        MERGE etl.Watermark AS t
        USING (
            SELECT 'SalesOrders' AS TableName,
                   MAX(CAST(OrderDate AS DATE)) AS LastLoadDate,
                   @Rows AS RowCnt
            FROM EntrepriseDB.dbo.SalesOrders
        ) AS s ON t.TableName = s.TableName COLLATE French_CI_AS
        WHEN MATCHED     THEN UPDATE SET t.LastLoadDate = s.LastLoadDate, t.RowCnt = s.RowCnt
        WHEN NOT MATCHED THEN INSERT (TableName, LastLoadDate, RowCnt) VALUES (s.TableName, s.LastLoadDate, s.RowCnt);

        EXEC etl.usp_LogEnd @JobId, 'Success', @Rows;
    END TRY
    BEGIN CATCH
        DECLARE @E1 NVARCHAR(MAX) = ERROR_MESSAGE();
        INSERT INTO etl.ErrorLog (JobId, StepName, ErrorTime, ErrorMessage) VALUES (@JobId, 'LoadDimDate', GETDATE(), @E1);
        EXEC etl.usp_LogEnd @JobId, 'Failed', 0, @E1;
        THROW;
    END CATCH
END
GO

-- ── usp_LoadDimRegion ────────────────────────────────────────
IF OBJECT_ID('etl.usp_LoadDimRegion','P') IS NOT NULL DROP PROCEDURE etl.usp_LoadDimRegion;
GO
CREATE PROCEDURE etl.usp_LoadDimRegion
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @JobId INT, @Rows INT = 0;
    EXEC etl.usp_LogStart 'LoadDimRegion', @JobId OUTPUT;
    BEGIN TRY
        INSERT INTO dim.DimRegion (RegionName)
        SELECT DISTINCT ISNULL(so.ShippingCity, so.ShippingCountry) COLLATE French_CI_AS AS RegionName
        FROM EntrepriseDB.dbo.SalesOrders so
        WHERE ISNULL(so.ShippingCity, so.ShippingCountry) IS NOT NULL
          AND NOT EXISTS (
              SELECT 1 FROM dim.DimRegion r
              WHERE r.RegionName = ISNULL(so.ShippingCity, so.ShippingCountry) COLLATE French_CI_AS
          );
        SET @Rows = @@ROWCOUNT;
        EXEC etl.usp_LogEnd @JobId, 'Success', @Rows;
    END TRY
    BEGIN CATCH
        DECLARE @E2 NVARCHAR(MAX) = ERROR_MESSAGE();
        INSERT INTO etl.ErrorLog (JobId, StepName, ErrorTime, ErrorMessage) VALUES (@JobId, 'LoadDimRegion', GETDATE(), @E2);
        EXEC etl.usp_LogEnd @JobId, 'Failed', 0, @E2;
        THROW;
    END CATCH
END
GO

-- ── usp_LoadDimCustomer ──────────────────────────────────────
IF OBJECT_ID('etl.usp_LoadDimCustomer','P') IS NOT NULL DROP PROCEDURE etl.usp_LoadDimCustomer;
GO
CREATE PROCEDURE etl.usp_LoadDimCustomer
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @JobId INT, @Rows INT = 0;
    EXEC etl.usp_LogStart 'LoadDimCustomer', @JobId OUTPUT;
    BEGIN TRY
        -- Stage
        TRUNCATE TABLE staging.Customer;
        INSERT INTO staging.Customer (CustomerID, Name, Region, ModifiedDate)
        SELECT
            c.CustomerID,
            CASE WHEN c.CustomerType = 'Company'
                 THEN ISNULL(c.CompanyName, 'Unknown')
                 ELSE LTRIM(RTRIM(ISNULL(c.FirstName,'') + ' ' + ISNULL(c.LastName,'')))
            END COLLATE French_CI_AS AS Name,
            ISNULL(c.City, ISNULL(c.State, ISNULL(c.Country,'Unknown'))) COLLATE French_CI_AS AS Region,
            c.LastModified
        FROM EntrepriseDB.dbo.Customers c
        WHERE c.IsActive = 1;

        -- SCD2: expire changed rows
        UPDATE d SET d.ExpirationDate = GETDATE(), d.IsCurrent = 0
        FROM dim.DimCustomer d
        INNER JOIN staging.Customer s ON d.CustomerID = s.CustomerID AND d.IsCurrent = 1
        WHERE d.Name <> s.Name OR ISNULL(d.Region,'') <> ISNULL(s.Region,'');

        -- Insert new or re-inserted after expiry
        INSERT INTO dim.DimCustomer (CustomerID, Name, Region, EffectiveDate, ExpirationDate, IsCurrent)
        SELECT s.CustomerID, s.Name, s.Region, GETDATE(), CAST('9999-12-31' AS DATETIME), 1
        FROM staging.Customer s
        WHERE NOT EXISTS (
            SELECT 1 FROM dim.DimCustomer d
            WHERE d.CustomerID = s.CustomerID AND d.IsCurrent = 1
        );
        SET @Rows = @@ROWCOUNT;

        MERGE etl.Watermark AS t
        USING (SELECT 'Customers' AS TableName, MAX(ModifiedDate) AS LastLoadDate, COUNT(*) AS RowCnt FROM staging.Customer) AS s
        ON t.TableName = s.TableName COLLATE French_CI_AS
        WHEN MATCHED     THEN UPDATE SET t.LastLoadDate = s.LastLoadDate, t.RowCnt = s.RowCnt
        WHEN NOT MATCHED THEN INSERT (TableName, LastLoadDate, RowCnt) VALUES (s.TableName, s.LastLoadDate, s.RowCnt);

        EXEC etl.usp_LogEnd @JobId, 'Success', @Rows;
    END TRY
    BEGIN CATCH
        DECLARE @E3 NVARCHAR(MAX) = ERROR_MESSAGE();
        INSERT INTO etl.ErrorLog (JobId, StepName, ErrorTime, ErrorMessage) VALUES (@JobId, 'LoadDimCustomer', GETDATE(), @E3);
        EXEC etl.usp_LogEnd @JobId, 'Failed', 0, @E3;
        THROW;
    END CATCH
END
GO

-- ── usp_LoadDimProduct ───────────────────────────────────────
IF OBJECT_ID('etl.usp_LoadDimProduct','P') IS NOT NULL DROP PROCEDURE etl.usp_LoadDimProduct;
GO
CREATE PROCEDURE etl.usp_LoadDimProduct
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @JobId INT, @Rows INT = 0;
    EXEC etl.usp_LogStart 'LoadDimProduct', @JobId OUTPUT;
    BEGIN TRY
        TRUNCATE TABLE staging.Product;
        INSERT INTO staging.Product (ProductID, Name, Category, ModifiedDate)
        SELECT
            p.ProductID,
            p.ProductName COLLATE French_CI_AS AS Name,
            ISNULL(pc.CategoryName, 'Uncategorized') COLLATE French_CI_AS AS Category,
            p.LastModified
        FROM EntrepriseDB.dbo.Products p
        LEFT JOIN EntrepriseDB.dbo.ProductCategories pc ON p.CategoryID = pc.CategoryID
        WHERE p.IsActive = 1;

        -- SCD2 expire
        UPDATE d SET d.ExpirationDate = GETDATE(), d.IsCurrent = 0
        FROM dim.DimProduct d
        INNER JOIN staging.Product s ON d.ProductID = s.ProductID AND d.IsCurrent = 1
        WHERE d.Name <> s.Name OR ISNULL(d.Category,'') <> ISNULL(s.Category,'');

        -- Insert new / re-insert
        INSERT INTO dim.DimProduct (ProductID, Name, Category, EffectiveDate, ExpirationDate, IsCurrent)
        SELECT s.ProductID, s.Name, s.Category, GETDATE(), CAST('9999-12-31' AS DATETIME), 1
        FROM staging.Product s
        WHERE NOT EXISTS (
            SELECT 1 FROM dim.DimProduct d
            WHERE d.ProductID = s.ProductID AND d.IsCurrent = 1
        );
        SET @Rows = @@ROWCOUNT;

        MERGE etl.Watermark AS t
        USING (SELECT 'Products' AS TableName, MAX(ModifiedDate) AS LastLoadDate, COUNT(*) AS RowCnt FROM staging.Product) AS s
        ON t.TableName = s.TableName COLLATE French_CI_AS
        WHEN MATCHED     THEN UPDATE SET t.LastLoadDate = s.LastLoadDate, t.RowCnt = s.RowCnt
        WHEN NOT MATCHED THEN INSERT (TableName, LastLoadDate, RowCnt) VALUES (s.TableName, s.LastLoadDate, s.RowCnt);

        EXEC etl.usp_LogEnd @JobId, 'Success', @Rows;
    END TRY
    BEGIN CATCH
        DECLARE @E4 NVARCHAR(MAX) = ERROR_MESSAGE();
        INSERT INTO etl.ErrorLog (JobId, StepName, ErrorTime, ErrorMessage) VALUES (@JobId, 'LoadDimProduct', GETDATE(), @E4);
        EXEC etl.usp_LogEnd @JobId, 'Failed', 0, @E4;
        THROW;
    END CATCH
END
GO

-- ── usp_LoadDimEmployee ──────────────────────────────────────
IF OBJECT_ID('etl.usp_LoadDimEmployee','P') IS NOT NULL DROP PROCEDURE etl.usp_LoadDimEmployee;
GO
CREATE PROCEDURE etl.usp_LoadDimEmployee
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @JobId INT, @Rows INT = 0;
    EXEC etl.usp_LogStart 'LoadDimEmployee', @JobId OUTPUT;
    BEGIN TRY
        TRUNCATE TABLE staging.Employee;
        INSERT INTO staging.Employee (EmployeeID, Name, Department, ModifiedDate)
        SELECT
            e.EmployeeID,
            LTRIM(RTRIM(ISNULL(e.FirstName,'') + ' ' + ISNULL(e.LastName,''))) COLLATE French_CI_AS AS Name,
            ISNULL(d.DepartmentName, 'Unknown') COLLATE French_CI_AS AS Department,
            e.LastModified
        FROM EntrepriseDB.dbo.Employees e
        LEFT JOIN EntrepriseDB.dbo.Departments d ON e.DepartmentID = d.DepartmentID
        WHERE e.IsActive = 1;

        -- SCD2 expire
        UPDATE dim SET dim.ExpirationDate = GETDATE(), dim.IsCurrent = 0
        FROM dim.DimEmployee dim
        INNER JOIN staging.Employee s ON dim.EmployeeID = s.EmployeeID AND dim.IsCurrent = 1
        WHERE dim.Name <> s.Name OR ISNULL(dim.Department,'') <> ISNULL(s.Department,'');

        -- Insert new
        INSERT INTO dim.DimEmployee (EmployeeID, Name, Department, EffectiveDate, ExpirationDate, IsCurrent)
        SELECT s.EmployeeID, s.Name, s.Department, GETDATE(), CAST('9999-12-31' AS DATETIME), 1
        FROM staging.Employee s
        WHERE NOT EXISTS (
            SELECT 1 FROM dim.DimEmployee d
            WHERE d.EmployeeID = s.EmployeeID AND d.IsCurrent = 1
        );
        SET @Rows = @@ROWCOUNT;

        MERGE etl.Watermark AS t
        USING (SELECT 'Employees' AS TableName, MAX(ModifiedDate) AS LastLoadDate, COUNT(*) AS RowCnt FROM staging.Employee) AS s
        ON t.TableName = s.TableName COLLATE French_CI_AS
        WHEN MATCHED     THEN UPDATE SET t.LastLoadDate = s.LastLoadDate, t.RowCnt = s.RowCnt
        WHEN NOT MATCHED THEN INSERT (TableName, LastLoadDate, RowCnt) VALUES (s.TableName, s.LastLoadDate, s.RowCnt);

        EXEC etl.usp_LogEnd @JobId, 'Success', @Rows;
    END TRY
    BEGIN CATCH
        DECLARE @E5 NVARCHAR(MAX) = ERROR_MESSAGE();
        INSERT INTO etl.ErrorLog (JobId, StepName, ErrorTime, ErrorMessage) VALUES (@JobId, 'LoadDimEmployee', GETDATE(), @E5);
        EXEC etl.usp_LogEnd @JobId, 'Failed', 0, @E5;
        THROW;
    END CATCH
END
GO

-- ── usp_LoadFactSales ────────────────────────────────────────
IF OBJECT_ID('etl.usp_LoadFactSales','P') IS NOT NULL DROP PROCEDURE etl.usp_LoadFactSales;
GO
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE PROCEDURE etl.usp_LoadFactSales
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @JobId INT, @Rows INT = 0, @LastLoad DATETIME = '1900-01-01';
    EXEC etl.usp_LogStart 'LoadFactSales', @JobId OUTPUT;
    BEGIN TRY
        -- Watermark: only load new / modified orders
        SELECT @LastLoad = ISNULL(LastLoadDate, '1900-01-01')
        FROM etl.Watermark WHERE TableName = 'SalesOrders';

        TRUNCATE TABLE staging.Sales;
        INSERT INTO staging.Sales (SalesID, SalesDate, ProductID, CustomerID, RegionID, Quantity, UnitPrice, Discount, ModifiedDate)
        SELECT
            sod.OrderDetailID                                               AS SalesID,
            CAST(so.OrderDate AS DATE)                                      AS SalesDate,
            sod.ProductID,
            so.CustomerID,
            ISNULL(dr.RegionKey, 0)                                        AS RegionID,
            sod.Quantity,
            sod.UnitPrice,
            CAST(ISNULL(sod.DiscountPercent, 0) / 100.0 AS DECIMAL(5,4))  AS Discount,
            sod.LastModified
        FROM EntrepriseDB.dbo.SalesOrderDetails sod
        INNER JOIN EntrepriseDB.dbo.SalesOrders so ON sod.SalesOrderID = so.SalesOrderID
        LEFT  JOIN dim.DimRegion dr ON dr.RegionName = ISNULL(so.ShippingCity, so.ShippingCountry) COLLATE French_CI_AS
        WHERE so.OrderStatus COLLATE French_CI_AS NOT IN ('Cancelled','Draft')
          AND so.LastModified > @LastLoad;

        -- Load fact (skip already existing rows, only modify CostAmount since SalesAmount is a computed column)
        INSERT INTO fact.FactSales (DateKey, ProductKey, CustomerKey, RegionKey, EmployeeKey, Quantity, UnitPrice, Discount, CostAmount)
        SELECT
            ISNULL(d.DateKey,  CONVERT(INT, CONVERT(VARCHAR(8), s.SalesDate, 112))) AS DateKey,
            ISNULL(dp.ProductKey,  0)                                               AS ProductKey,
            ISNULL(dc.CustomerKey, 0)                                               AS CustomerKey,
            s.RegionID                                                              AS RegionKey,
            ISNULL(de.EmployeeKey, 0)                                              AS EmployeeKey,
            s.Quantity,
            s.UnitPrice,
            s.Discount,
            CAST(s.Quantity * ISNULL(p.StandardCost, s.UnitPrice * 0.6) AS DECIMAL(18,2)) AS CostAmount
        FROM staging.Sales s
        LEFT JOIN dim.DimDate     d  ON d.DateKey     = CONVERT(INT, CONVERT(VARCHAR(8), s.SalesDate, 112))
        LEFT JOIN dim.DimProduct  dp ON dp.ProductID  = s.ProductID  AND dp.IsCurrent = 1
        LEFT JOIN dim.DimCustomer dc ON dc.CustomerID = s.CustomerID AND dc.IsCurrent = 1
        LEFT JOIN dim.DimEmployee de ON de.EmployeeID = (
            SELECT TOP 1 so2.SalesRepID
            FROM EntrepriseDB.dbo.SalesOrders so2
            WHERE so2.CustomerID = s.CustomerID
            ORDER BY so2.OrderDate DESC
        ) AND de.IsCurrent = 1
        LEFT JOIN EntrepriseDB.dbo.Products p ON p.ProductID = s.ProductID
        WHERE NOT EXISTS (
            SELECT 1 FROM fact.FactSales fs
            WHERE fs.DateKey     = CONVERT(INT, CONVERT(VARCHAR(8), s.SalesDate, 112))
              AND fs.ProductKey  = ISNULL(dp.ProductKey,  0)
              AND fs.CustomerKey = ISNULL(dc.CustomerKey, 0)
              AND fs.Quantity    = s.Quantity
        );
        SET @Rows = @@ROWCOUNT;

        MERGE etl.Watermark AS t
        USING (SELECT 'SalesOrders' AS TableName, MAX(ModifiedDate) AS LastLoadDate, @Rows AS RowCnt FROM staging.Sales) AS s
        ON t.TableName COLLATE French_CI_AS = s.TableName COLLATE French_CI_AS
        WHEN MATCHED     THEN UPDATE SET t.LastLoadDate = s.LastLoadDate, t.RowCnt = s.RowCnt
        WHEN NOT MATCHED THEN INSERT (TableName, LastLoadDate, RowCnt) VALUES (s.TableName, s.LastLoadDate, s.RowCnt);

        EXEC etl.usp_LogEnd @JobId, 'Success', @Rows;
    END TRY
    BEGIN CATCH
        DECLARE @E6 NVARCHAR(MAX) = ERROR_MESSAGE();
        INSERT INTO etl.ErrorLog (JobId, StepName, ErrorTime, ErrorMessage) VALUES (@JobId, 'LoadFactSales', GETDATE(), @E6);
        EXEC etl.usp_LogEnd @JobId, 'Failed', 0, @E6;
        THROW;
    END CATCH
END
GO

-- ── usp_LoadFactInventory ────────────────────────────────────
IF OBJECT_ID('etl.usp_LoadFactInventory','P') IS NOT NULL DROP PROCEDURE etl.usp_LoadFactInventory;
GO
CREATE PROCEDURE etl.usp_LoadFactInventory
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @JobId INT, @Rows INT = 0,
            @TodayKey INT = CONVERT(INT, CONVERT(VARCHAR(8), GETDATE(), 112));
    EXEC etl.usp_LogStart 'LoadFactInventory', @JobId OUTPUT;
    BEGIN TRY
        TRUNCATE TABLE staging.Inventory;
        INSERT INTO staging.Inventory (ProductID, LocationID, DateKey, QuantityOnHand, QuantityReserved)
        SELECT
            i.ProductID,
            i.LocationID,
            ISNULL(CONVERT(INT, CONVERT(VARCHAR(8), i.LastStockCountDate, 112)), @TodayKey) AS DateKey,
            i.QuantityOnHand,
            ISNULL(i.QuantityReserved, 0)
        FROM EntrepriseDB.dbo.InventoryStock i
        WHERE i.ProductID IS NOT NULL;

        -- Snapshot: delete today's rows then reload
        DELETE FROM fact.FactInventory WHERE DateKey = @TodayKey;

        INSERT INTO fact.FactInventory (DateKey, ProductKey, RegionKey, QuantityOnHand, QuantityReserved)
        SELECT
            si.DateKey,
            ISNULL(dp.ProductKey, 0) AS ProductKey,
            ISNULL(dr.RegionKey,  0) AS RegionKey,
            si.QuantityOnHand,
            si.QuantityReserved
        FROM staging.Inventory si
        LEFT JOIN dim.DimProduct dp ON dp.ProductID  = si.ProductID AND dp.IsCurrent = 1
        LEFT JOIN EntrepriseDB.dbo.Locations loc ON loc.LocationID = si.LocationID
        LEFT JOIN dim.DimRegion dr ON dr.RegionName = ISNULL(loc.City, loc.Country) COLLATE French_CI_AS;
        SET @Rows = @@ROWCOUNT;

        MERGE etl.Watermark AS t
        USING (SELECT 'InventoryStock' AS TableName, GETDATE() AS LastLoadDate, @Rows AS RowCnt) AS s
        ON t.TableName = s.TableName COLLATE French_CI_AS
        WHEN MATCHED     THEN UPDATE SET t.LastLoadDate = s.LastLoadDate, t.RowCnt = s.RowCnt
        WHEN NOT MATCHED THEN INSERT (TableName, LastLoadDate, RowCnt) VALUES (s.TableName, s.LastLoadDate, s.RowCnt);

        EXEC etl.usp_LogEnd @JobId, 'Success', @Rows;
    END TRY
    BEGIN CATCH
        DECLARE @E7 NVARCHAR(MAX) = ERROR_MESSAGE();
        INSERT INTO etl.ErrorLog (JobId, StepName, ErrorTime, ErrorMessage) VALUES (@JobId, 'LoadFactInventory', GETDATE(), @E7);
        EXEC etl.usp_LogEnd @JobId, 'Failed', 0, @E7;
        THROW;
    END CATCH
END
GO

-- ── usp_ValidateLoad (called by DemoLoad package) ────────────
IF OBJECT_ID('etl.usp_ValidateLoad','P') IS NOT NULL DROP PROCEDURE etl.usp_ValidateLoad;
GO
CREATE PROCEDURE etl.usp_ValidateLoad
AS
BEGIN
    SET NOCOUNT ON;
    SELECT [Table] = 'dim.DimDate',      [Rows] = COUNT(*) FROM dim.DimDate      UNION ALL
    SELECT          'dim.DimCustomer',               COUNT(*) FROM dim.DimCustomer UNION ALL
    SELECT          'dim.DimProduct',                COUNT(*) FROM dim.DimProduct  UNION ALL
    SELECT          'dim.DimRegion',                 COUNT(*) FROM dim.DimRegion   UNION ALL
    SELECT          'dim.DimEmployee',               COUNT(*) FROM dim.DimEmployee UNION ALL
    SELECT          'fact.FactSales',                COUNT(*) FROM fact.FactSales   UNION ALL
    SELECT          'fact.FactInventory',            COUNT(*) FROM fact.FactInventory;
END
GO

-- ============================================================
-- 4. REPORTING VIEWS
-- ============================================================

-- Sales by Month
CREATE OR ALTER VIEW rpt.vw_SalesByMonth AS
SELECT
    d.[Year],
    d.[Month],
    DATEFROMPARTS(d.[Year], d.[Month], 1) AS MonthDate,
    SUM(fs.SalesAmount)                   AS TotalRevenue,
    SUM(fs.CostAmount)                    AS TotalCost,
    SUM(fs.SalesAmount - fs.CostAmount)   AS GrossProfit,
    SUM(fs.Quantity)                       AS TotalQuantity,
    COUNT(*)                               AS OrderLines
FROM fact.FactSales fs
JOIN dim.DimDate d ON fs.DateKey = d.DateKey
GROUP BY d.[Year], d.[Month];
GO

-- Sales by Product Category
CREATE OR ALTER VIEW rpt.vw_SalesByProduct AS
SELECT
    dp.Name        AS ProductName,
    dp.Category,
    SUM(fs.SalesAmount)  AS TotalRevenue,
    SUM(fs.Quantity)      AS TotalQuantity,
    AVG(fs.Discount)      AS AvgDiscount,
    SUM(fs.SalesAmount - fs.CostAmount) AS GrossProfit
FROM fact.FactSales fs
JOIN dim.DimProduct dp ON fs.ProductKey = dp.ProductKey
GROUP BY dp.Name, dp.Category;
GO

-- Top Customers
CREATE OR ALTER VIEW rpt.vw_SalesByCustomer AS
SELECT
    dc.Name                         AS CustomerName,
    dc.Region,
    SUM(fs.SalesAmount)             AS TotalRevenue,
    SUM(fs.Quantity)                AS TotalQuantity,
    COUNT(DISTINCT fs.DateKey)      AS ActiveDays
FROM fact.FactSales fs
JOIN dim.DimCustomer dc ON fs.CustomerKey = dc.CustomerKey AND dc.IsCurrent = 1
GROUP BY dc.Name, dc.Region;
GO

-- Sales by Region
CREATE OR ALTER VIEW rpt.vw_SalesByRegion AS
SELECT
    dr.RegionName,
    SUM(fs.SalesAmount) AS TotalRevenue,
    SUM(fs.Quantity)    AS TotalQuantity,
    COUNT(*)            AS OrderLines
FROM fact.FactSales fs
JOIN dim.DimRegion dr ON fs.RegionKey = dr.RegionKey
GROUP BY dr.RegionName;
GO

-- Inventory Status
CREATE OR ALTER VIEW rpt.vw_InventoryStatus AS
SELECT
    dp.Name            AS ProductName,
    dp.Category,
    dr.RegionName,
    SUM(fi.QuantityOnHand)                           AS TotalOnHand,
    SUM(fi.QuantityReserved)                         AS TotalReserved,
    SUM(fi.QuantityOnHand - fi.QuantityReserved)     AS Available
FROM fact.FactInventory fi
JOIN dim.DimProduct dp ON fi.ProductKey = dp.ProductKey AND dp.IsCurrent = 1
JOIN dim.DimRegion  dr ON fi.RegionKey  = dr.RegionKey
GROUP BY dp.Name, dp.Category, dr.RegionName;
GO

-- ETL Run Summary
CREATE OR ALTER VIEW rpt.vw_ETLSummary AS
SELECT
    jl.JobId,
    jl.JobName,
    jl.StartTime,
    jl.EndTime,
    jl.[Status],
    jl.RowsProcessed,
    DATEDIFF(SECOND, jl.StartTime, jl.EndTime) AS DurationSec,
    jl.ErrorMessage
FROM etl.JobLog jl;
GO

PRINT '=== ExtendDW.sql completed successfully ===';
