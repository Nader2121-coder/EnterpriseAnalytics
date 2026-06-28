using Microsoft.VisualStudio.TestTools.UnitTesting;
using EnterpriseAnalytics.Core;

namespace EnterpriseAnalytics.Tests.CoreTests
{
    [TestClass]
    public class CoreTests
    {
        [TestMethod]
        public void SampleTest()
        {
            var customer = new Customer { CustomerId = 1, Name = "Acme", Region = "North" };
            Assert.AreEqual(1, customer.CustomerId);
        }
    }
}