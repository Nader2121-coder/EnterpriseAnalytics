using System.Web.Mvc;
using System.Collections.Generic;
using System.Data.SqlClient;

namespace EnterpriseAnalytics.Dashboard.Controllers
{
    public class HRController : Controller
    {
        // JSON endpoint for employee salary snapshots
        public JsonResult Salary()
        {
            var cs = System.Configuration.ConfigurationManager.ConnectionStrings["EnterpriseDW"].ConnectionString;
            var rows = new List<Dictionary<string, object>>();
            using (var conn = new SqlConnection(cs))
            using (var cmd = new SqlCommand(@"SELECT d.FullDate AS Date, e.FirstName + ' ' + e.LastName AS Employee,
                                          dept.DepartmentName, f.SalaryAmount
                                          FROM fact.FactEmployeeSalary f
                                          JOIN dim.DimDate d ON f.DateKey = d.DateKey
                                          JOIN dim.DimEmployee e ON f.EmployeeKey = e.EmployeeKey
                                          JOIN dim.DimDepartment dept ON f.DepartmentKey = dept.DepartmentKey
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
                            ["Employee"] = rdr["Employee"],
                            ["Department"] = rdr["DepartmentName"],
                            ["Salary"] = rdr["SalaryAmount"]
                        };
                        rows.Add(dict);
                    }
                }
            }
            return Json(rows, JsonRequestBehavior.AllowGet);
        }

        public ActionResult SalaryView()
        {
            return View();
        }
    }
}