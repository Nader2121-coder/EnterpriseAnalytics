using System;
using System.Collections.Generic;

namespace EnterpriseAnalytics.Core
{
    public interface IRepository<T> where T : class
    {
        IEnumerable<T> GetAll();
        T GetById(object id);
        void Add(T entity);
        void Update(T entity);
        void Delete(T entity);
    }
}