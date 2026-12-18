# 🧱 FilterWall

> Every connection, in view. The decision is yours.

[![Report Bug](https://img.shields.io/badge/Report-Bug-red)](https://github.com/VidiPT89/FilterWall/issues)
[![Request Feature](https://img.shields.io/badge/Request-Feature-blue)](https://github.com/VidiPT89/FilterWall/issues)
[![macOS](https://img.shields.io/badge/macOS-14%2B-black)](https://github.com/VidiPT89/FilterWall)

## ✨ Features

- ✅ Live view of the connections this Mac opens, with the app, destination, port, protocol and direction
- ✅ Connection alert when an app or a background process reaches the network without a rule, with Allow and Deny
- ✅ Silent mode: new connections are allowed, or denied, without an alert, and stay ready to review
- ✅ Rules for an app, domain, address, port, protocol and direction, permanent or temporary
- ✅ Rule groups, profiles for Home, Work and Travel, and optional profile switching when the Mac joins a known Wi-Fi network
- ✅ Local blocklists for advertising, tracking, malware and fraud, plus lists you create or import
- ✅ Activity log kept on this Mac, with filters and CSV export
- ✅ Menu bar panel with protection state, recent traffic, pending decisions and quick controls
- ✅ A short opening presentation with the app mark, then the main window
- ✅ Language button for Portuguese (Portugal) and English, switchable immediately
- ✅ Dark, light and system appearance, in Settings
- ✅ Entirely local, with no accounts, analytics or third-party dependencies

## 🛠️ Tech Stack

| Category | Technology |
|----------|------------|
| Language | Swift 5.9 |
| Interface | SwiftUI, AppKit |
| Connections | macOS socket table, local name cache |
| Enforcement | Packet filter anchor, after administrator approval |
| Preferences | UserDefaults |
| Build | Swift Package Manager |
| Tests | XCTest, GitHub Actions |
| Platform | macOS 14 or later |

## 🚀 Quick Start

### Prerequisites

- macOS 14 or later
- Xcode 15 or later, with command line tools selected

### Installation

```bash
git clone https://github.com/VidiPT89/FilterWall.git
cd FilterWall
scripts/install.sh
```

`scripts/install.sh` builds the app, installs it in `/Applications` (replacing an older copy) and opens it. To build without installing, run `scripts/build-app.sh` and open `build/FilterWall.app`. The app uses an ad hoc local signature; distribution outside your own Mac requires Developer ID signing and notarization, which this repository does not include.

For development, open `Package.swift` in Xcode or use `swift run`.

## 📖 Usage

1. The opening presentation fades into the main window. It shows the creator, [ividi.dev](https://ividi.dev/) and [GitHub](https://github.com/VidiPT89/), and can be skipped.
2. The language button switches Portuguese (Portugal) and English immediately. Appearance, Dark, Light or System, is in **Settings**.
3. **Overview** shows protection state, traffic, waiting decisions and the apps using the network now.
4. **Connections** lists live traffic. Choose a row to allow, deny or create a rule.
5. When a new connection has no rule, the alert asks what to do. Silent mode records the decision for later review.
6. **Rules**, **Lists** and **Activity** hold the decisions, the blocklists and the log. The log stays on this Mac.
7. The menu bar icon keeps protection available when the window is closed. `⌘,` opens Settings.

Blocking uses the macOS packet filter after you approve it once. If that approval is declined, FilterWall keeps monitoring and says that blocking is off. This build enforces destination rules through that packet filter. Per-app filtering at the system content-filter level needs Apple's Network Extension entitlement, which this repository does not include.

## 🧪 Testing

```bash
swift test
scripts/build-app.sh
```

Tests cover rule priority, domain matching, temporary rules, profiles, blocklists, rule import and export, the generated packet-filter anchor, and that every user-facing string exists in Portuguese (Portugal) and English. The administrator-authorized packet filter itself is not invoked by automated tests.

## 🔒 Privacy

See the full [privacy policy](PRIVACY.md). Connections, rules and the activity log stay on this Mac. FilterWall has no account, analytics or application server.

## 📄 License

Distributed under the MIT License. See [LICENSE](LICENSE) for details. The license is repository documentation and is not included in the app interface or bundle.

## 👨‍💻 Author

**David Arsénio Martins**

- 🌐 Website: [ividi.dev](https://ividi.dev/)
- 🐙 GitHub: [@VidiPT89](https://github.com/VidiPT89/)

## 🤝 Contributing

Issues and feature requests are welcome on the [issues page](https://github.com/VidiPT89/FilterWall/issues).

---

<p align="center">Developed by <a href="https://ividi.dev/">David Arsénio Martins</a></p>
<p align="center">⭐ If you like this project, give it a star!</p>
