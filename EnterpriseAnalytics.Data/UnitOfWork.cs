using System;

namespace EnterpriseAnalytics.Data
{
    public class UnitOfWork : Core.IUnitOfWork
    {
        private readonly EnterpriseDbContext _context;
        private bool _disposed;

        public UnitOfWork(EnterpriseDbContext context)
        {
            _context = context;
        }

        public void Commit()
        {
            // No transactional commit needed for the simple ADO.NET demo
        }

        protected virtual void Dispose(bool disposing)
        {
            if (!_disposed)
            {
                if (disposing)
                {
                    _context?.Dispose();
                }
                _disposed = true;
            }
        }

        public void Dispose()
        {
            Dispose(true);
            GC.SuppressFinalize(this);
        }
    }
}