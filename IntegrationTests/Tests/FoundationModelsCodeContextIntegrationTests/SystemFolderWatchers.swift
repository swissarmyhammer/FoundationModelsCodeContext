import Testing

/// The parent suite of the tests that make a `FolderWatcher` of the system FSEvents service
/// (`RealFSEventsWatcherTests`, `OneFolderWatcherTests`). It runs its child suites, and their
/// tests, one at a time.
///
/// `OneFolderWatcherTests` reads `FolderWatcher.liveSystemWatcherCount`, a count of the whole test
/// process, before and after a step. A watcher of the system that a different test makes or
/// releases between the two readings changes that count, and the check then fails for a reason that
/// is not the code under test. Each test of this package that makes a watcher of the system is a
/// child of this suite, so no two of them overlap. No other test of this package makes one:
/// `withLiveContext` gives each live context no event source.
@Suite(.serialized)
enum SystemFolderWatchers {}
