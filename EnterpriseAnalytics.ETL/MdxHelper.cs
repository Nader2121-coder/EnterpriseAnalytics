using System;
using System.Collections.Generic;
using Microsoft.AnalysisServices.AdomdClient;

namespace EnterpriseAnalytics.ETL
{
    public static class MdxHelper
    {
        public static List<Dictionary<string, object>> ExecuteMdx(string mdx)
        {
            var result = new List<Dictionary<string, object>>();
            var connStr = "Data Source=localhost;Initial Catalog=EnterpriseAnalytics_Tabular;";
            using var conn = new AdomdConnection(connStr);
            conn.Open();
            using var cmd = new AdomdCommand(mdx, conn);
            using var reader = cmd.ExecuteReader();
            while (reader.Read())
            {
                var row = new Dictionary<string, object>();
                for (int i = 0; i < reader.FieldCount; i++)
                    row[reader.GetName(i)] = reader.GetValue(i);
                result.Add(row);
            }
            return result;
        }
    }
}