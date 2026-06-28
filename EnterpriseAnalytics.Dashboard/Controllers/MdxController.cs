using System.Web.Mvc;
using System.Collections.Generic;
using EnterpriseAnalytics.ETL; // reuse the MDX helper we already wrote in the ETL project

namespace EnterpriseAnalytics.Dashboard.Controllers
{
    public class MdxController : Controller
    {
        // GET: /Mdx/SalesYtd
        public JsonResult SalesYtd()
        {
            const string mdx = @"SELECT {[Measures].[Sales Amount]} ON COLUMNS, {[dim_Date].[Calendar].[Year].Members} ON ROWS FROM [EnterpriseAnalytics_Tabular]";
            List<Dictionary<string, object>> data = MdxHelper.ExecuteMdx(mdx);
            return Json(data, JsonRequestBehavior.AllowGet);
        }
    }
}