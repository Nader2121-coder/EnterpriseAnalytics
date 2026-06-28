using System.Web.Mvc;
using System.Collections.Generic;
using System.Data.SqlClient;

namespace EnterpriseAnalytics.Dashboard.Controllers
{
    public class MarketingController : Controller
    {
        // JSON endpoint for campaign responses
        public JsonResult CampaignResponses()
        {
            var cs = System.Configuration.ConfigurationManager.ConnectionStrings["EnterpriseDW"].ConnectionString;
            var rows = new List<Dictionary<string, object>>();
            using (var conn = new SqlConnection(cs))
            using (var cmd = new SqlCommand(@"SELECT d.FullDate AS Date, c.CampaignName, cust.FirstName + ' ' + cust.LastName AS Customer,
                                          f.Channel, f.Outcome
                                          FROM fact.FactCampaignResponse f
                                          JOIN dim.DimDate d ON f.DateKey = d.DateKey
                                          JOIN dim.DimCampaign c ON f.CampaignKey = c.CampaignKey
                                          JOIN dim.DimCustomer cust ON f.CustomerKey = cust.CustomerKey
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
                            ["Campaign"] = rdr["CampaignName"],
                            ["Customer"] = rdr["Customer"],
                            ["Channel"] = rdr["Channel"],
                            ["Outcome"] = rdr["Outcome"]
                        };
                        rows.Add(dict);
                    }
                }
            }
            return Json(rows, JsonRequestBehavior.AllowGet);
        }

        public ActionResult CampaignView()
        {
            return View();
        }
    }
}