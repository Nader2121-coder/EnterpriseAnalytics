using System;

namespace EnterpriseAnalytics.Core
{
    public class CustomException : Exception
    {
        public CustomException(string message) : base(message) { }
    }
}