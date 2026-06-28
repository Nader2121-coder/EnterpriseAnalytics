using System;

namespace EnterpriseAnalytics.Core
{
    public interface IUnitOfWork : IDisposable
    {
        void Commit();
    }
}