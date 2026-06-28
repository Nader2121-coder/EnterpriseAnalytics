using System.Web.Mvc;
using System.Collections.Generic;
using System.Data.SqlClient;

namespace EnterpriseAnalytics.Dashboard.Controllers
{
    public class InventoryController : Controller
    {
        // JSON endpoint for current stock snapshot
        public JsonResult Stock()
        {
            var cs = System.Configuration.ConfigurationManager.ConnectionStrings["EnterpriseDW"].ConnectionString;
            var rows = new List<Dictionary<string, object>>();
            using (var conn = new SqlConnection(cs))
            using (var cmd = new SqlCommand(@"SELECT d.FullDate AS Date, p.ProductName, l.LocationName, f.QuantityOnHand, f.QuantityAvailable
                                          FROM fact.FactInventory f
                                          JOIN dim.DimDate d    ON f.DateKey = d.DateKey
                                          JOIN dim.DimProduct p ON f.ProductKey = p.ProductKey
                                          JOIN dim.DimLocation l ON f.LocationKey = l.LocationKey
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
                            ["Product"] = rdr["ProductName"],
                            ["Location"] = rdr["LocationName"],
                            ["OnHand"] = rdr["QuantityOnHand"],
                            ["Available"] = rdr["QuantityAvailable"]
                        };
                        rows.Add(dict);
                    }
                }
            }
            return Json(rows, JsonRequestBehavior.AllowGet);
        }

        public ActionResult StockView()
        {
            return View();
        }
    }
}