/// The debounce interval of a `Watcher` in the tests: one second.
///
/// It is the default of the `debounceInterval` parameter of the public `Watcher` initializer, and
/// the interval of the watcher that `CodeContext` makes (`CodeContext.watcherDebounceInterval`).
/// Neither value is reachable from the tests, so this one constant states it for every test that
/// waits out a debounce window or gives a `Watcher` its interval.
let watcherDebounceInterval: Duration = .seconds(1)
