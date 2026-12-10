import FoundationModelsExtras

/// The change log of the index (`Store.indexChanges`): a `KeyedChangeLog` of FoundationModelsExtras
/// whose key is the path of a file, relative to the workspace root.
///
/// The log keeps the newest change of each path. A reader far behind gets the newest change of each
/// file, a delete included, and no `RESYNC_REQUIRED` for an older change that it missed. The memory
/// is one change for each path that the log saw, for the life of the store.
typealias IndexChangeLog = KeyedChangeLog<ChangedIDs, String>

extension KeyedChangeLog where Event == ChangedIDs, Key == String {
    /// Stores one change of the index as the newest change of each path that it names.
    ///
    /// The paths of a change are its keys, in the order `added`, `changed`, `removed`: a reader gets
    /// the change while it is the newest change of one of its paths.
    ///
    /// - Parameter ids: The paths of the change. A change that names no path records nothing.
    func append(_ ids: ChangedIDs) {
        let paths = ids.added + ids.changed + ids.removed
        guard let key = paths.first else {
            return
        }
        append(ids, key: key, relatedKeys: Array(paths.dropFirst()))
    }
}
