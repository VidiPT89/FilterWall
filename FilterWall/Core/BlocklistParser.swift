import Foundation

/// Reads host lists in `hosts` format ("0.0.0.0 ads.example.com") or one domain per line.
enum BlocklistParser {
    struct Result: Equatable, Sendable {
        var hosts: [String]
        var invalidLines: Int
        var duplicates: Int
    }

    private static let sinkAddresses: Set<String> = ["0.0.0.0", "127.0.0.1", "::", "::1", "0:0:0:0:0:0:0:0"]
    private static let localNames: Set<String> = [
        "localhost", "localhost.localdomain", "local", "broadcasthost", "ip6-localhost", "ip6-loopback",
        "ip6-localnet", "ip6-mcastprefix", "ip6-allnodes", "ip6-allrouters", "ip6-allhosts", "0.0.0.0",
    ]

    static func parse(_ text: String) -> Result {
        var seen = Set<String>()
        var hosts: [String] = []
        var invalid = 0
        var duplicates = 0

        text.enumerateLines { rawLine, _ in
            var line = Substring(rawLine)
            if let comment = line.firstIndex(where: { $0 == "#" || $0 == "!" }) { line = line[..<comment] }
            let fields = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard !fields.isEmpty else { return }

            var candidates = fields[...]
            if fields.count > 1, sinkAddresses.contains(String(fields[0])) {
                candidates = fields.dropFirst()
            } else if fields.count > 1 {
                invalid += 1
                return
            }
            for field in candidates {
                var name = HostName.normalize(String(field))
                if name.hasPrefix("||") { name.removeFirst(2) }
                if name.hasSuffix("^") { name.removeLast() }
                if name.hasPrefix("*.") { name.removeFirst(2) }
                if localNames.contains(name) { continue }
                guard HostName.isValid(name) else {
                    invalid += 1
                    continue
                }
                if seen.insert(name).inserted {
                    hosts.append(name)
                } else {
                    duplicates += 1
                }
            }
        }
        return Result(hosts: hosts.sorted(), invalidLines: invalid, duplicates: duplicates)
    }
}
