import Foundation

/// An IPv4 or IPv6 address as raw bytes, comparable within its family.
struct IPAddress: Hashable, Sendable, Comparable {
    let bytes: [UInt8]

    var isIPv4: Bool { bytes.count == 4 }

    init?(_ text: String) {
        var trimmed = text.trimmingCharacters(in: .whitespaces)
        if let percent = trimmed.firstIndex(of: "%") { trimmed = String(trimmed[..<percent]) }
        guard !trimmed.isEmpty else { return nil }
        var v4 = in_addr()
        if trimmed.withCString({ inet_pton(AF_INET, $0, &v4) }) == 1 {
            bytes = withUnsafeBytes(of: &v4) { Array($0) }
            return
        }
        var v6 = in6_addr()
        if trimmed.withCString({ inet_pton(AF_INET6, $0, &v6) }) == 1 {
            bytes = withUnsafeBytes(of: &v6) { Array($0) }
            return
        }
        return nil
    }

    private init(bytes: [UInt8]) { self.bytes = bytes }

    static func < (lhs: IPAddress, rhs: IPAddress) -> Bool {
        guard lhs.bytes.count == rhs.bytes.count else { return lhs.bytes.count < rhs.bytes.count }
        return lhs.bytes.lexicographicallyPrecedes(rhs.bytes)
    }

    var isLoopback: Bool {
        if isIPv4 { return bytes[0] == 127 }
        return bytes.dropLast().allSatisfy { $0 == 0 } && bytes.last == 1
    }

    /// Addresses that never leave the local network: private, link-local and unique-local ranges.
    var isPrivate: Bool {
        if isIPv4 {
            return bytes[0] == 10 || (bytes[0] == 172 && (16...31).contains(bytes[1])) || (bytes[0] == 192 && bytes[1] == 168)
                || (bytes[0] == 169 && bytes[1] == 254)
        }
        return bytes[0] & 0xFE == 0xFC || (bytes[0] == 0xFE && bytes[1] & 0xC0 == 0x80)
    }

    fileprivate func masked(prefix: Int, fill: UInt8) -> IPAddress {
        var result = bytes
        for index in result.indices {
            let bitStart = index * 8
            if bitStart >= prefix {
                result[index] = fill
            } else if bitStart + 8 > prefix {
                let keep = prefix - bitStart
                let mask = UInt8(truncatingIfNeeded: 0xFF << (8 - keep))
                result[index] = (result[index] & mask) | (fill & ~mask)
            }
        }
        return IPAddress(bytes: result)
    }
}

/// A closed range of addresses written as one address, a CIDR block or "first-last".
struct IPRange: Hashable, Sendable {
    let lower: IPAddress
    let upper: IPAddress

    init?(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if let slash = trimmed.firstIndex(of: "/") {
            guard let base = IPAddress(String(trimmed[..<slash])),
                  let prefix = Int(trimmed[trimmed.index(after: slash)...]),
                  prefix >= 0, prefix <= base.bytes.count * 8 else { return nil }
            lower = base.masked(prefix: prefix, fill: 0x00)
            upper = base.masked(prefix: prefix, fill: 0xFF)
        } else if let dash = trimmed.firstIndex(of: "-") {
            guard let first = IPAddress(String(trimmed[..<dash])),
                  let last = IPAddress(String(trimmed[trimmed.index(after: dash)...])),
                  first.bytes.count == last.bytes.count else { return nil }
            lower = min(first, last)
            upper = max(first, last)
        } else {
            guard let single = IPAddress(trimmed) else { return nil }
            lower = single
            upper = single
        }
    }

    var isSingle: Bool { lower == upper }

    func contains(_ address: IPAddress) -> Bool {
        address.bytes.count == lower.bytes.count && address >= lower && address <= upper
    }
}

enum HostName {
    /// Lowercases and strips a trailing dot, so comparisons are stable.
    static func normalize(_ host: String) -> String {
        var value = host.trimmingCharacters(in: .whitespaces).lowercased()
        while value.hasSuffix(".") { value.removeLast() }
        return value
    }

    /// True when `host` is `domain` or sits anywhere below it.
    static func matches(_ host: String, domain: String) -> Bool {
        let host = normalize(host), domain = normalize(domain)
        guard !domain.isEmpty else { return false }
        return host == domain || host.hasSuffix("." + domain)
    }

    /// A plausible host name: labels of letters, digits and hyphens with at least one dot.
    static func isValid(_ host: String) -> Bool {
        let value = normalize(host)
        guard value.count <= 253, value.contains("."), IPAddress(value) == nil else { return false }
        for label in value.split(separator: ".", omittingEmptySubsequences: false) {
            guard !label.isEmpty, label.count <= 63, label.first != "-", label.last != "-" else { return false }
            for scalar in label.unicodeScalars {
                let isAllowed = (scalar.value >= 97 && scalar.value <= 122) || (scalar.value >= 48 && scalar.value <= 57)
                    || scalar == "-" || scalar == "_"
                guard isAllowed else { return false }
            }
        }
        return true
    }

    /// The registrable-looking parent: the last two labels of the name.
    static func parentDomain(_ host: String) -> String {
        let labels = normalize(host).split(separator: ".")
        guard labels.count > 2 else { return normalize(host) }
        return labels.suffix(2).joined(separator: ".")
    }
}
