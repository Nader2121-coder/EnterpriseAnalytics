/*
   CreateSourceDB.sql
   Sets up the source database "EntrepriseDB" with required tables only.
   No sample data is inserted – the script assumes the database already contains real data.
*/

-- Create database if it doesn't exist
IF DB_ID(N'EntrepriseDB') IS NULL
BEGIN
    CREATE DATABASE EntrepriseDB;
    PRINT 'Database EntrepriseDB created.';
END
ELSE
BEGIN
    PRINT 'Database EntrepriseDB already exists.';
END
GO

USE EntrepriseDB;
GO

/* -----------------------------------------------------------
   Customers dimension table (source)
   ----------------------------------------------------------- */
IF OBJECT_ID(N'dbo.Customers', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Customers (
        CustomerKey   INT IDENTITY(1,1) PRIMARY KEY,
        CustomerName  NVARCHAR(100) NOT NULL,
        Email        NVARCHAR(150) NOT NULL,
        CreatedDate  DATETIME NOT NULL CONSTRAINT DF_Customers_CreatedDate DEFAULT GETDATE()
    );
    PRINT 'Table dbo.Customers created.';
END
GO

/* -----------------------------------------------------------
   Products dimension table (source)
   ----------------------------------------------------------- */
IF OBJECT_ID(N'dbo.Products', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Products (
        ProductKey   INT IDENTITY(1,1) PRIMARY KEY,
        ProductName  NVARCHAR(100) NOT NULL,
        Category     NVARCHAR(50) NULL,
        UnitPrice    DECIMAL(12,2) NOT NULL,
        CreatedDate  DATETIME NOT NULL CONSTRAINT DF_Products_CreatedDate DEFAULT GETDATE()
    );
    PRINT 'Table dbo.Products created.';
END
GO

/* -----------------------------------------------------------
   Sales fact table (source transactional data)
   ----------------------------------------------------------- */
IF OBJECT_ID(N'dbo.Sales', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Sales (
        SalesKey   INT IDENTITY(1,1) PRIMARY KEY,
        CustomerID INT NOT NULL,
        ProductID INT NOT NULL,
        SaleDate    DATE NOT NULL,
        Quantity    INT NOT NULL,
        UnitPrice   DECIMAL(12,2) NOT NULL,
        Discount    DECIMAL(5,2) NOT NULL DEFAULT 0,
        CONSTRAINT CK_Sales_Quantity CHECK (Quantity > 0),
        CONSTRAINT CK_Sales_Discount CHECK (Discount >= 0 AND Discount <= 100)
    );
    PRINT 'Table dbo.Sales created.';
END
GO
