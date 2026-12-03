#if Generational
    public import Store

    extension Storage.Generational: Store.Generational.`Protocol`
    where Allocation: ~Copyable, Element: ~Copyable {}
#endif
