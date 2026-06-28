using System;
using EnterpriseAnalytics.Core;
using EnterpriseAnalytics.Data;
using System.Configuration;

namespace EnterpriseAnalytics.ETL
{
    class Program
    {
        static void Main(string[] args)
        {
            // Test DB connection
            Console.WriteLine("Testing DB connection...");
            using (var ctx = new EnterpriseDbContext())
            {
                var count = ctx.GetCustomerCount();
                Console.WriteLine($"Customers in EntrepriseDB: {count}");
            }

            // ---------- Simple ETL implementation ----------
            // Load sales from source DB and populate the data warehouse (EnterpriseDW)
            Console.WriteLine("Starting simple ETL load from EntrepriseDB to EnterpriseDW...");
            var sourceConnStr = System.Configuration.ConfigurationManager.ConnectionStrings["EnterpriseDb"].ConnectionString;
            var dwConnStr = System.Configuration.ConfigurationManager.ConnectionStrings["EnterpriseDW"].ConnectionString;

            using (var src = new System.Data.SqlClient.SqlConnection(sourceConnStr))
            using (var dw = new System.Data.SqlClient.SqlConnection(dwConnStr))
            {
                src.Open();
                dw.Open();
                // Load distinct customers into dim.DimCustomer (SCD‑2 simplified)
                using (var cmd = new System.Data.SqlClient.SqlCommand("SELECT CustomerID, CustomerName FROM dbo.Customers", src))
                using (var rdr = cmd.ExecuteReader())
                {
                    while (rdr.Read())
                    {
                        int custId = rdr.GetInt32(0);
                        string name = rdr.GetString(1);
                        var ins = new System.Data.SqlClient.SqlCommand(
                            "IF NOT EXISTS (SELECT 1 FROM dim.DimCustomer WHERE CustomerID = @CustomerID) " +
                            "INSERT INTO dim.DimCustomer (CustomerID, Name, EffectiveDate, ExpirationDate, IsCurrent) " +
                            "VALUES (@CustomerID, @Name, GETDATE(), CONVERT(DATETIME, '9999‑12‑31'), 1)", dw);
                        ins.Parameters.AddWithValue("@CustomerID", custId);
                        ins.Parameters.AddWithValue("@Name", name);
                        ins.ExecuteNonQuery();
                    }
                }

                // Load distinct products into dim.DimProduct
                using (var cmd = new System.Data.SqlClient.SqlCommand("SELECT ProductKey, ProductName, Category FROM dbo.Products", src))
                using (var rdr = cmd.ExecuteReader())
                {
                    while (rdr.Read())
                    {
                        int prodId = rdr.GetInt32(0);
                        string prodName = rdr.GetString(1);
                        string cat = rdr.IsDBNull(2) ? null : rdr.GetString(2);
                        var ins = new System.Data.SqlClient.SqlCommand(
                            "IF NOT EXISTS (SELECT 1 FROM dim.DimProduct WHERE ProductID = @ProductID) " +
                            "INSERT INTO dim.DimProduct (ProductID, Name, Category, EffectiveDate, ExpirationDate, IsCurrent) " +
                            "VALUES (@ProductID, @Name, @Category, GETDATE(), CONVERT(DATETIME, '9999‑12‑31'), 1)", dw);
                        ins.Parameters.AddWithValue("@ProductID", prodId);
                        ins.Parameters.AddWithValue("@Name", prodName);
                        ins.Parameters.AddWithValue("@Category", (object)cat ?? DBNull.Value);
                        ins.ExecuteNonQuery();
                    }
                }

                // Load sales into fact.FactSales (simple load, assuming DateKey = SalesDate yyyymmdd)
                using (var cmd = new System.Data.SqlClient.SqlCommand("SELECT SalesKey, SaleDate, CustomerID, ProductID, Quantity, UnitPrice, Discount FROM dbo.Sales", src))
                using (var rdr = cmd.ExecuteReader())
                {
                    while (rdr.Read())
                    {
                        int salesKey = rdr.GetInt32(0);
                        DateTime saleDate = rdr.GetDateTime(1);
                        int custKey = rdr.GetInt32(2);
                        int prodKey = rdr.GetInt32(3);
                        int qty = rdr.GetInt32(4);
                        decimal price = rdr.GetDecimal(5);
                        decimal discount = rdr.GetDecimal(6);

                        // Ensure date dimension exists
                        int dateKey = int.Parse(saleDate.ToString("yyyyMMdd"));
                        var dateCheck = new System.Data.SqlClient.SqlCommand(
                            "IF NOT EXISTS (SELECT 1 FROM dim.DimDate WHERE DateKey = @DateKey) " +
                            "INSERT INTO dim.DimDate (DateKey, FullDate, Year, Quarter, Month, Day, IsWeekend) " +
                            "VALUES (@DateKey, @FullDate, DATEPART(YEAR,@FullDate), DATEPART(QUARTER,@FullDate), DATEPART(MONTH,@FullDate), DATEPART(DAY,@FullDate), CASE WHEN DATEPART(WEEKDAY,@FullDate) IN (1,7) THEN 1 ELSE 0 END)", dw);
                        dateCheck.Parameters.AddWithValue("@DateKey", dateKey);
                        dateCheck.Parameters.AddWithValue("@FullDate", saleDate);
                        dateCheck.ExecuteNonQuery();

                        // Insert fact row (RegionKey default 0 for now, EmployeeKey NULL)
                        var insFact = new System.Data.SqlClient.SqlCommand(
                            "INSERT INTO fact.FactSales (DateKey, ProductKey, CustomerKey, RegionKey, Quantity, UnitPrice, Discount) " +
                            "SELECT d.DateKey, p.ProductKey, c.CustomerKey, ISNULL(r.RegionKey,0), @Qty, @Price, @Discount " +
                            "FROM dim.DimDate d, dim.DimProduct p, dim.DimCustomer c " +
                            "LEFT JOIN dim.DimRegion r ON 1=0 " + // placeholder region
                            "WHERE d.DateKey = @DateKey AND p.ProductID = @ProdID AND c.CustomerID = @CustID", dw);
                        insFact.Parameters.AddWithValue("@DateKey", dateKey);
                        insFact.Parameters.AddWithValue("@ProdID", prodKey);
                        insFact.Parameters.AddWithValue("@CustID", custKey);
                        insFact.Parameters.AddWithValue("@Qty", qty);
                        insFact.Parameters.AddWithValue("@Price", price);
                        insFact.Parameters.AddWithValue("@Discount", discount);
                        insFact.ExecuteNonQuery();
                    }
                    }
                             // ---------- INVENTORY ----------
                Console.WriteLine("Loading Inventory Locations → DimLocation …");
                using (var cmd = new System.Data.SqlClient.SqlCommand("SELECT LocationID, LocationName, Address, City, Country FROM dbo.InventoryLocations", src))
                using (var rdr = cmd.ExecuteReader())
                {
                    while (rdr.Read())
                    {
                        int locId = rdr.GetInt32(0);
                        string name = rdr.IsDBNull(1) ? null : rdr.GetString(1);
                        string addr = rdr.IsDBNull(2) ? null : rdr.GetString(2);
                        string city = rdr.IsDBNull(3) ? null : rdr.GetString(3);
                        string country = rdr.IsDBNull(4) ? null : rdr.GetString(4);

                        var ins = new System.Data.SqlClient.SqlCommand(
                            "IF NOT EXISTS (SELECT 1 FROM dim.DimLocation WHERE LocationID = @LocationID) " +
                            "INSERT INTO dim.DimLocation (LocationID, LocationName, Address, City, Country, EffectiveDate, ExpirationDate, IsCurrent) " +
                            "VALUES (@LocationID, @LocationName, @Address, @City, @Country, GETDATE(), CONVERT(DATETIME, '9999-12-31'), 1)", dw);
                        ins.Parameters.AddWithValue("@LocationID", locId);
                        ins.Parameters.AddWithValue("@LocationName", (object)name ?? DBNull.Value);
                        ins.Parameters.AddWithValue("@Address", (object)addr ?? DBNull.Value);
                        ins.Parameters.AddWithValue("@City", (object)city ?? DBNull.Value);
                        ins.Parameters.AddWithValue("@Country", (object)country ?? DBNull.Value);
                        ins.ExecuteNonQuery();
                    }
                }

                // Load inventory stock into FactInventory
                Console.WriteLine("Loading Inventory Stock → FactInventory …");
                using (var cmd = new System.Data.SqlClient.SqlCommand(
                    "SELECT i.ProductID, i.LocationID, i.QuantityOnHand, i.QuantityAvailable, i.LastUpdated FROM dbo.InventoryStock i", src))
                using (var rdr = cmd.ExecuteReader())
                {
                    while (rdr.Read())
                    {
                        int prodId = rdr.GetInt32(0);
                        int locId = rdr.GetInt32(1);
                        int qtyOnHand = rdr.GetInt32(2);
                        int qtyAvail = rdr.GetInt32(3);
                        DateTime lastUpd = rdr.GetDateTime(4);
                        int dateKey = int.Parse(lastUpd.ToString("yyyyMMdd"));

                        // Ensure DimDate exists
                        var dateCheck = new System.Data.SqlClient.SqlCommand(
                            "IF NOT EXISTS (SELECT 1 FROM dim.DimDate WHERE DateKey = @DateKey) " +
                            "INSERT INTO dim.DimDate (DateKey,FullDate,Year,Quarter,Month,Day,IsWeekend) " +
                            "VALUES (@DateKey,@FullDate,DATEPART(YEAR,@FullDate),DATEPART(QUARTER,@FullDate),DATEPART(MONTH,@FullDate),DATEPART(DAY,@FullDate),CASE WHEN DATEPART(WEEKDAY,@FullDate) IN (1,7) THEN 1 ELSE 0 END)", dw);
                        dateCheck.Parameters.AddWithValue("@DateKey", dateKey);
                        dateCheck.Parameters.AddWithValue("@FullDate", lastUpd);
                        dateCheck.ExecuteNonQuery();

                        var insFact = new System.Data.SqlClient.SqlCommand(
                            "INSERT INTO fact.FactInventory (DateKey,ProductKey,LocationKey,QuantityOnHand,QuantityAvailable) " +
                            "SELECT d.DateKey,p.ProductKey,l.LocationKey,@QtyOnHand,@QtyAvail " +
                            "FROM dim.DimDate d, dim.DimProduct p, dim.DimLocation l " +
                            "WHERE d.DateKey = @DateKey AND p.ProductID = @ProdID AND l.LocationID = @LocID", dw);
                        insFact.Parameters.AddWithValue("@DateKey", dateKey);
                        insFact.Parameters.AddWithValue("@ProdID", prodId);
                        insFact.Parameters.AddWithValue("@LocID", locId);
                        insFact.Parameters.AddWithValue("@QtyOnHand", qtyOnHand);
                        insFact.Parameters.AddWithValue("@QtyAvail", qtyAvail);
                        insFact.ExecuteNonQuery();
                    }
                }

                // ---------- FINANCE ----------
                Console.WriteLine("Loading Financial Accounts → DimAccount …");
                using (var cmd = new System.Data.SqlClient.SqlCommand(
                    "SELECT AccountID, AccountCode, AccountName, AccountType FROM dbo.FinancialAccounts", src))
                using (var rdr = cmd.ExecuteReader())
                {
                    while (rdr.Read())
                    {
                        int accId = rdr.GetInt32(0);
                        string code = rdr.IsDBNull(1) ? null : rdr.GetString(1);
                        string name = rdr.IsDBNull(2) ? null : rdr.GetString(2);
                        string type = rdr.IsDBNull(3) ? null : rdr.GetString(3);

                        var ins = new System.Data.SqlClient.SqlCommand(
                            "IF NOT EXISTS (SELECT 1 FROM dim.DimAccount WHERE AccountID = @AccountID) " +
                            "INSERT INTO dim.DimAccount (AccountID, AccountCode, AccountName, AccountType, EffectiveDate, ExpirationDate, IsCurrent) " +
                            "VALUES (@AccountID, @AccountCode, @AccountName, @AccountType, GETDATE(), CONVERT(DATETIME, '9999-12-31'), 1)", dw);
                        ins.Parameters.AddWithValue("@AccountID", accId);
                        ins.Parameters.AddWithValue("@AccountCode", (object)code ?? DBNull.Value);
                        ins.Parameters.AddWithValue("@AccountName", (object)name ?? DBNull.Value);
                        ins.Parameters.AddWithValue("@AccountType", (object)type ?? DBNull.Value);
                        ins.ExecuteNonQuery();
                    }
                }

                // Load journal entries into FactJournal
                Console.WriteLine("Loading Journal Entries → FactJournal …");
                using (var cmd = new System.Data.SqlClient.SqlCommand(
                    "SELECT JournalID, EntryDate, AccountID, Debit, Credit, Description FROM dbo.JournalEntries", src))
                using (var rdr = cmd.ExecuteReader())
                {
                    while (rdr.Read())
                    {
                        DateTime entryDate = rdr.GetDateTime(1);
                        int accountId = rdr.GetInt32(2);
                        decimal debit = rdr.GetDecimal(3);
                        decimal credit = rdr.GetDecimal(4);
                        string desc = rdr.IsDBNull(5) ? null : rdr.GetString(5);
                        int dateKey = int.Parse(entryDate.ToString("yyyyMMdd"));

                        // Ensure DimDate exists
                        var dateCheck = new System.Data.SqlClient.SqlCommand(
                            "IF NOT EXISTS (SELECT 1 FROM dim.DimDate WHERE DateKey = @DateKey) " +
                            "INSERT INTO dim.DimDate (DateKey,FullDate,Year,Quarter,Month,Day,IsWeekend) " +
                            "VALUES (@DateKey,@FullDate,DATEPART(YEAR,@FullDate),DATEPART(QUARTER,@FullDate),DATEPART(MONTH,@FullDate),DATEPART(DAY,@FullDate),CASE WHEN DATEPART(WEEKDAY,@FullDate) IN (1,7) THEN 1 ELSE 0 END)", dw);
                        dateCheck.Parameters.AddWithValue("@DateKey", dateKey);
                        dateCheck.Parameters.AddWithValue("@FullDate", entryDate);
                        dateCheck.ExecuteNonQuery();

                        var insFact = new System.Data.SqlClient.SqlCommand(
                            "INSERT INTO fact.FactJournal (DateKey, AccountKey, Debit, Credit, Description) " +
                            "SELECT d.DateKey, a.AccountKey, @Debit, @Credit, @Description " +
                            "FROM dim.DimDate d, dim.DimAccount a " +
                            "WHERE d.DateKey = @DateKey AND a.AccountID = @AccountID", dw);
                        insFact.Parameters.AddWithValue("@DateKey", dateKey);
                        insFact.Parameters.AddWithValue("@AccountID", accountId);
                        insFact.Parameters.AddWithValue("@Debit", debit);
                        insFact.Parameters.AddWithValue("@Credit", credit);
                        insFact.Parameters.AddWithValue("@Description", (object)desc ?? DBNull.Value);
                        insFact.ExecuteNonQuery();
                    }
                }

                // ---------- HR ----------
                Console.WriteLine("Loading Departments → DimDepartment …");
                using (var cmd = new System.Data.SqlClient.SqlCommand(
                    "SELECT DepartmentID, DepartmentName, ManagerID FROM dbo.Departments", src))
                using (var rdr = cmd.ExecuteReader())
                {
                    while (rdr.Read())
                    {
                        int deptId = rdr.GetInt32(0);
                        string name = rdr.IsDBNull(1) ? null : rdr.GetString(1);
                        int? managerId = rdr.IsDBNull(2) ? (int?)null : rdr.GetInt32(2);

                        var ins = new System.Data.SqlClient.SqlCommand(
                            "IF NOT EXISTS (SELECT 1 FROM dim.DimDepartment WHERE DepartmentID = @DepartmentID) " +
                            "INSERT INTO dim.DimDepartment (DepartmentID, DepartmentName, ManagerKey, EffectiveDate, ExpirationDate, IsCurrent) " +
                            "SELECT @DepartmentID, @DepartmentName, ISNULL(m.EmployeeKey,0), GETDATE(), CONVERT(DATETIME,'9999-12-31'), 1 " +
                            "FROM dim.DimEmployee m WHERE m.EmployeeID = @ManagerID", dw);
                        ins.Parameters.AddWithValue("@DepartmentID", deptId);
                        ins.Parameters.AddWithValue("@DepartmentName", (object)name ?? DBNull.Value);
                        ins.Parameters.AddWithValue("@ManagerID", (object)managerId ?? DBNull.Value);
                        ins.ExecuteNonQuery();
                    }
                }

                // Load employee salaries (snapshot per month)
                Console.WriteLine("Loading Employee Salary → FactEmployeeSalary …");
                using (var cmd = new System.Data.SqlClient.SqlCommand(
                    "SELECT EmployeeID, DepartmentID, Salary, HireDate FROM dbo.Employees WHERE IsActive = 1", src))
                using (var rdr = cmd.ExecuteReader())
                {
                    while (rdr.Read())
                    {
                        int empId = rdr.GetInt32(0);
                        int? deptId = rdr.IsDBNull(1) ? (int?)null : rdr.GetInt32(1);
                        decimal salary = rdr.GetDecimal(2);
                        DateTime hire = rdr.GetDateTime(3);
                        DateTime snapshot = DateTime.Today;
                        int dateKey = int.Parse(snapshot.ToString("yyyyMMdd"));

                        // Ensure DimDate for snapshot
                        var dateCheck = new System.Data.SqlClient.SqlCommand(
                            "IF NOT EXISTS (SELECT 1 FROM dim.DimDate WHERE DateKey = @DateKey) " +
                            "INSERT INTO dim.DimDate (DateKey,FullDate,Year,Quarter,Month,Day,IsWeekend) " +
                            "VALUES (@DateKey,@FullDate,DATEPART(YEAR,@FullDate),DATEPART(QUARTER,@FullDate),DATEPART(MONTH,@FullDate),DATEPART(DAY,@FullDate),CASE WHEN DATEPART(WEEKDAY,@FullDate) IN (1,7) THEN 1 ELSE 0 END)", dw);
                        dateCheck.Parameters.AddWithValue("@DateKey", dateKey);
                        dateCheck.Parameters.AddWithValue("@FullDate", snapshot);
                        dateCheck.ExecuteNonQuery();

                        var insFact = new System.Data.SqlClient.SqlCommand(
                            "INSERT INTO fact.FactEmployeeSalary (DateKey, EmployeeKey, DepartmentKey, SalaryAmount) " +
                            "SELECT d.DateKey, e.EmployeeKey, ISNULL(dpt.DepartmentKey,0), @Salary " +
                            "FROM dim.DimDate d, dim.DimEmployee e " +
                            "LEFT JOIN dim.DimDepartment dpt ON dpt.DepartmentID = @DeptID " +
                            "WHERE d.DateKey = @DateKey AND e.EmployeeID = @EmpID", dw);
                        insFact.Parameters.AddWithValue("@DateKey", dateKey);
                        insFact.Parameters.AddWithValue("@EmpID", empId);
                        insFact.Parameters.AddWithValue("@DeptID", (object)deptId ?? DBNull.Value);
                        insFact.Parameters.AddWithValue("@Salary", salary);
                        insFact.ExecuteNonQuery();
                    }
                }

                // ---------- MARKETING ----------
                Console.WriteLine("Loading Campaigns → DimCampaign …");
                using (var cmd = new System.Data.SqlClient.SqlCommand(
                    "SELECT CampaignID, CampaignName, StartDate, EndDate, Budget, OwnerID FROM dbo.Campaigns", src))
                using (var rdr = cmd.ExecuteReader())
                {
                    while (rdr.Read())
                    {
                        int campaignId = rdr.GetInt32(0);
                        string name = rdr.IsDBNull(1) ? null : rdr.GetString(1);
                        DateTime? start = rdr.IsDBNull(2) ? (DateTime?)null : rdr.GetDateTime(2);
                        DateTime? end = rdr.IsDBNull(3) ? (DateTime?)null : rdr.GetDateTime(3);
                        decimal? budget = rdr.IsDBNull(4) ? (decimal?)null : rdr.GetDecimal(4);
                        int? ownerId = rdr.IsDBNull(5) ? (int?)null : rdr.GetInt32(5);

                        var ins = new System.Data.SqlClient.SqlCommand(
                            "IF NOT EXISTS (SELECT 1 FROM dim.DimCampaign WHERE CampaignID = @CampaignID) " +
                            "INSERT INTO dim.DimCampaign (CampaignID, CampaignName, StartDate, EndDate, Budget, OwnerKey, EffectiveDate, ExpirationDate, IsCurrent) " +
                            "SELECT @CampaignID, @CampaignName, @StartDate, @EndDate, @Budget, ISNULL(e.EmployeeKey,0), GETDATE(), CONVERT(DATETIME,'9999-12-31'), 1 " +
                            "FROM dim.DimEmployee e WHERE e.EmployeeID = @OwnerID", dw);
                        ins.Parameters.AddWithValue("@CampaignID", campaignId);
                        ins.Parameters.AddWithValue("@CampaignName", (object)name ?? DBNull.Value);
                        ins.Parameters.AddWithValue("@StartDate", (object)start ?? DBNull.Value);
                        ins.Parameters.AddWithValue("@EndDate", (object)end ?? DBNull.Value);
                        ins.Parameters.AddWithValue("@Budget", (object)budget ?? DBNull.Value);
                        ins.Parameters.AddWithValue("@OwnerID", (object)ownerId ?? DBNull.Value);
                        ins.ExecuteNonQuery();
                    }
                }

                // Load campaign responses → FactCampaignResponse
                Console.WriteLine("Loading Campaign Responses → FactCampaignResponse …");
                using (var cmd = new System.Data.SqlClient.SqlCommand(
                    "SELECT CampaignID, CustomerID, ResponseDate, Channel, Outcome FROM dbo.CampaignResponses", src))
                using (var rdr = cmd.ExecuteReader())
                {
                    while (rdr.Read())
                    {
                        int campaignId = rdr.GetInt32(0);
                        int custId = rdr.GetInt32(1);
                        DateTime respDate = rdr.GetDateTime(2);
                        string channel = rdr.IsDBNull(3) ? null : rdr.GetString(3);
                        string outcome = rdr.IsDBNull(4) ? null : rdr.GetString(4);
                        int dateKey = int.Parse(respDate.ToString("yyyyMMdd"));

                        // Ensure DimDate exists
                        var dateCheck = new System.Data.SqlClient.SqlCommand(
                            "IF NOT EXISTS (SELECT 1 FROM dim.DimDate WHERE DateKey = @DateKey) " +
                            "INSERT INTO dim.DimDate (DateKey,FullDate,Year,Quarter,Month,Day,IsWeekend) " +
                            "VALUES (@DateKey,@FullDate,DATEPART(YEAR,@FullDate),DATEPART(QUARTER,@FullDate),DATEPART(MONTH,@FullDate),DATEPART(DAY,@FullDate),CASE WHEN DATEPART(WEEKDAY,@FullDate) IN (1,7) THEN 1 ELSE 0 END)", dw);
                        dateCheck.Parameters.AddWithValue("@DateKey", dateKey);
                        dateCheck.Parameters.AddWithValue("@FullDate", respDate);
                        dateCheck.ExecuteNonQuery();

                        var insFact = new System.Data.SqlClient.SqlCommand(
                            "INSERT INTO fact.FactCampaignResponse (DateKey, CampaignKey, CustomerKey, Channel, Outcome, ResponseDate) " +
                            "SELECT d.DateKey, c.CampaignKey, cust.CustomerKey, @Channel, @Outcome, @ResponseDate " +
                            "FROM dim.DimDate d, dim.DimCampaign c, dim.DimCustomer cust " +
                            "WHERE d.DateKey = @DateKey AND c.CampaignID = @CampaignID AND cust.CustomerID = @CustomerID", dw);
                        insFact.Parameters.AddWithValue("@DateKey", dateKey);
                        insFact.Parameters.AddWithValue("@CampaignID", campaignId);
                        insFact.Parameters.AddWithValue("@CustomerID", custId);
                        insFact.Parameters.AddWithValue("@Channel", (object)channel ?? DBNull.Value);
                        insFact.Parameters.AddWithValue("@Outcome", (object)outcome ?? DBNull.Value);
                        insFact.Parameters.AddWithValue("@ResponseDate", respDate);
                        insFact.ExecuteNonQuery();
                    }
                }

            }
            Console.WriteLine("Simple ETL load completed.");

            // ----- MDX demo -----
            var mdx = @"SELECT {[Measures].[Sales Amount]} ON COLUMNS, {[dim_Date].[Calendar].[Year].Members} ON ROWS FROM [EnterpriseAnalytics_Tabular]";
            var mdxResult = MdxHelper.ExecuteMdx(mdx);
            Console.WriteLine("MDX Result (Yearly Sales Amount):");
            foreach (var row in mdxResult)
            {
                foreach (var kv in row)
                    Console.Write($"{kv.Key}={kv.Value} ");
                Console.WriteLine();
                Console.WriteLine("ETL process finished. Press any key to exit...");
                Console.ReadKey();
}
    }
}
}