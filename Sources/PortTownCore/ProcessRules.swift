import Foundation

enum ProcessRules {
    private static let databases: [String: String] = [
        "postgres": "Postgres",
        "mongod": "MongoDB",
        "mongos": "MongoDB",
        "redis-server": "Redis",
        "valkey-server": "Valkey",
        "mysqld": "MySQL",
        "mariadbd": "MariaDB",
        "memcached": "Memcached",
        "clickhouse": "ClickHouse",
        "influxd": "InfluxDB",
        "cockroach": "CockroachDB",
        "couchdb": "CouchDB",
        "etcd": "etcd",
        "qdrant": "Qdrant",
        "meilisearch": "Meilisearch",
        "typesense-server": "Typesense",
        "surreal": "SurrealDB",
    ]

    private static let containerPrograms: Set<String> = [
        "com.docker.backend", "com.docker.vpnkit", "vpnkit-bridge", "dockerd", "OrbStack Helper",
        "limactl", "colima", "podman", "gvproxy", "vfkit", "qemu-system-aarch64", "qemu-system-x86_64",
    ]

    private static let systemRoots = ["/System/", "/usr/libexec/", "/usr/sbin/", "/sbin/", "/Library/Apple/"]
    private static let languageRoots = ["/System/Library/Frameworks/Ruby.framework/"]
    private static let databaseApps = ["Postgres.app"]
    private static let languageApps = ["Python.app", "Xcode.app", "Xcode-beta.app"]

    static func databaseName(_ process: RunningProcess) -> String? {
        databases[program(process)]
    }

    static func isLeftOut(_ process: RunningProcess) -> Bool {
        isSystem(process.executable)
            || containerPrograms.contains(program(process))
            || isInsideApp(process)
    }

    static func needsProject(_ process: RunningProcess, home: String) -> Bool {
        process.executable.isEmpty || process.executable.hasPrefix(home + "/Library/")
    }

    static func program(_ process: RunningProcess) -> String {
        process.executable.isEmpty ? process.name : (process.executable as NSString).lastPathComponent
    }

    private static func isSystem(_ executable: String) -> Bool {
        systemRoots.contains { executable.hasPrefix($0) }
            && !languageRoots.contains { executable.hasPrefix($0) }
    }

    private static func isInsideApp(_ process: RunningProcess) -> Bool {
        guard let app = process.executable.split(separator: "/").first(where: { $0.hasSuffix(".app") }) else {
            return false
        }
        if databaseName(process) != nil, databaseApps.contains(String(app)) { return false }
        return !languageApps.contains(String(app))
    }
}
