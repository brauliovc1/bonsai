import Foundation

/// One of Docker's unnamed volumes that no container uses: what a container without a named volume left behind. It can
/// hold a database, so Bonsai only lists it; a person picks what goes.
public struct DockerVolume: Identifiable, Sendable, Equatable {
    /// 64 hexadecimal digits Docker made up.
    public var name: String
    public var createdAt: Date?
    /// nil until Docker has measured it.
    public var bytes: Int64?

    public init(name: String, createdAt: Date? = nil, bytes: Int64? = nil) {
        self.name = name
        self.createdAt = createdAt
        self.bytes = bytes
    }

    public var id: String { name }
    /// The first 12 digits, as Docker Desktop shows it.
    public var shortName: String { String(name.prefix(12)) }

    /// Docker names an unnamed volume with 64 hexadecimal digits. Anything else was named by a person or a tool
    /// (`myapp_postgres`) and is never listed.
    static func isUnnamed(_ name: String) -> Bool {
        name.utf8.count == 64 && name.utf8.allSatisfy { (0x30...0x39).contains($0) || (0x61...0x66).contains($0) }
    }
}
