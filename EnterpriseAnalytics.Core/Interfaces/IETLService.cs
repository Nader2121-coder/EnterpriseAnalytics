using System.Collections.Generic;

namespace EnterpriseAnalytics.Core
{
    public interface IETLService
    {
        void RunJob(string jobName);
        IEnumerable<string> ListJobs();
    }
}