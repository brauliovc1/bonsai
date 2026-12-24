import Darwin
import Foundation

/// How old and how big a folder is, from one walk of everything in it (links not followed, other volumes not entered).
struct FolderAge: Sendable, Equatable {
    enum Walk: Sendable, Equatable {
        case old(FolderAge)
        /// Something changed after the cutoff; the walk stopped there.
        case changedAfterCutoff
        /// Something in it couldn't be looked at.
        case unreadable
    }

    /// Allocated bytes, a hard-linked file counted once.
    var bytes: Int64 = 0
    /// The newest modification or creation date, folders included: adding, renaming or deleting an entry changes its
    /// folder's, and something copied or unpacked with its old date was still made that day.
    var newest: Date = .distantPast
    /// A `.git` file or folder is somewhere inside.
    var holdsGitRepo = false

    private struct Link: Hashable {
        var device: Int32
        var inode: UInt64
    }

    private static func date(_ time: timespec) -> Date {
        Date(timeIntervalSince1970: TimeInterval(time.tv_sec) + TimeInterval(time.tv_nsec) / 1_000_000_000)
    }

    static func walk(_ path: String, stopAfter cutoff: Date) -> Walk {
        guard let root = strdup(path) else { return .unreadable }
        defer { free(root) }
        var roots: [UnsafeMutablePointer<CChar>?] = [root, nil]
        guard let tree = fts_open(&roots, FTS_PHYSICAL | FTS_XDEV | FTS_NOCHDIR, nil) else { return .unreadable }
        defer { fts_close(tree) }

        var age = FolderAge()
        var linked: Set<Link> = []
        errno = 0
        while let entry = fts_read(tree) {
            switch Int32(entry.pointee.fts_info) {
            case FTS_DNR, FTS_ERR, FTS_NS: return .unreadable
            // A folder is seen twice; once is enough.
            case FTS_DP: continue
            default: break
            }
            guard let info = entry.pointee.fts_statp?.pointee else { return .unreadable }
            let changed = max(date(info.st_mtimespec), date(info.st_birthtimespec))
            if changed > cutoff { return .changedAfterCutoff }
            age.newest = max(age.newest, changed)
            if !age.holdsGitRepo, (String(cString: entry.pointee.fts_path) as NSString).lastPathComponent == ".git" {
                age.holdsGitRepo = true
            }
            let isFolder = info.st_mode & S_IFMT == S_IFDIR
            if isFolder || info.st_nlink < 2 || linked.insert(Link(device: info.st_dev, inode: info.st_ino)).inserted {
                age.bytes += Int64(info.st_blocks) * 512
            }
            errno = 0
        }
        return errno == 0 ? .old(age) : .unreadable
    }
}
