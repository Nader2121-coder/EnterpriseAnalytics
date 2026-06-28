using System.Web.Mvc;
using System.Collections.Generic;
using System.Data.SqlClient;

namespace EnterpriseAnalytics.Dashboard.Controllers
{
    public class FinanceController : Controller
    {
        // JSON endpoint for journal entries
        public JsonResult Journal()
        {
            var cs = System.Configuration.ConfigurationManager.ConnectionStrings["EnterpriseDW"].ConnectionString;
            var rows = new List<Dictionary<string, object>>();
            using (var conn = new SqlConnection(cs))
            using (var cmd = new SqlCommand(@"SELECT d.FullDate AS Date, a.AccountName, f.Debit, f.Credit, f.Description
                                          FROM fact.FactJournal f
                                          JOIN dim.DimDate d ON f.DateKey = d.DateKey
                                          JOIN dim.DimAccount a ON f.AccountKey = a.AccountKey
                                          ORDER BY d.FullDate DESC", conn))
            {
                conn.Open();
                using (var rdr = cmd.ExecuteReader())
                {
                    while (rdr.Read())
                    {
                        var dict = new Dictionary<string, object>
                        {
                            ["Date"] = rdr["Date"],
                            ["Account"] = rdr["AccountName"],
                            ["Debit"] = rdr["Debit"],
                            ["Credit"] = rdr["Credit"],
                            ["Description"] = rdr["Description"]
                        };
                        rows.Add(dict);
                    }
                }
            }
            return Json(rows, JsonRequestBehavior.AllowGet);
        }

        public ActionResult JournalView()
        {
            return View();
        }
    }
}