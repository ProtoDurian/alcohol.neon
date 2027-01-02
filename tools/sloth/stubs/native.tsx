// Any native-only package: every export is a function that does nothing.
const nothing = () => Object.assign(Promise.resolve(null), { remove() {} });
const any: unknown = new Proxy(nothing, {
  get: (target, key) =>
    key === '__esModule'
      ? true
      : key === 'then' || typeof key === 'symbol'
        ? undefined
        : key in target && key !== 'name' && key !== 'length'
          ? Reflect.get(target, key)
          : key === 'default'
            ? any
            : nothing,
});
module.exports = any;
