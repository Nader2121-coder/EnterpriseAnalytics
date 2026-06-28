using System;
using System.Data.SqlClient;
using EnterpriseAnalytics.Core;

namespace EnterpriseAnalytics.Data
{
    // Simple ADO.NET helper that mimics a DbContext for the demo
    public class EnterpriseDbContext : IDisposable
    {
        private readonly SqlConnection _conn;

        public EnterpriseDbContext()
        {
            // Reads the connection string from App.config (key "EnterpriseDb")
            var cs = System.Configuration.ConfigurationManager.ConnectionStrings["EnterpriseDb"].ConnectionString;
            _conn = new SqlConnection(cs);
            _conn.Open();
        }

        // Minimal method used by the ETL console to verify data access
        public int GetCustomerCount()
        {
            using (var cmd = new SqlCommand("SELECT COUNT(*) FROM dbo.Customers", _conn))
            {
                return (int)cmd.ExecuteScalar();
            }
        }

        public void Dispose()
        {
            _conn?.Close();
            _conn?.Dispose();
        }
    }
}