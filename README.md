<p align="center"><img src="docs/icon.png" width="160" alt="FilterWall app icon"></p>

# 🛡️ FilterWall

> Every connection your Mac makes, in plain sight. A native firewall for macOS: watch the traffic live, decide app by app, and shut the door with one click.

[![Report Bug](https://img.shields.io/badge/Report-Bug-red)](https://github.com/VidiPT89/FilterWall/issues) [![Request Feature](https://img.shields.io/badge/Request-Feature-blue)](https://github.com/VidiPT89/FilterWall/issues) [![macOS](https://github.com/VidiPT89/FilterWall/actions/workflows/macos.yml/badge.svg)](https://github.com/VidiPT89/FilterWall/actions/workflows/macos.yml)

<p align="center">
  <img src="docs/screenshots/dashboard.png" width="49%" alt="Dashboard with the protection state, traffic and the network view">
  <img src="docs/screenshots/alerts.png" width="49%" alt="Connection alerts asking to allow or block">
  <img src="docs/screenshots/apps.png" width="49%" alt="Apps with what each one did and how it is treated">
  <img src="docs/screenshots/rules.png" width="49%" alt="Rules written as plain sentences">
</p>

## ✨ Features

- ✅ Live connections: every flow as it opens, with the app, its icon, the host, port, protocol, direction and the verdict it got
- ✅ Apps at a glance: every app that used the network, what it sent and received, how often it was blocked, and one menu to allow it, block it or go back to asking
- ✅ Per-app rules: allow or block an app altogether, or only for a host, a domain and its subdomains, an address or range, a port or a protocol, incoming or outgoing; each rule reads as a plain sentence
- ✅ Connection alerts: when an app with no rule reaches out, a card asks what to do, with Allow or Block, once, for 15 minutes, for an hour, until the app quits, or forever, with a countdown to the default answer and a plain-language note on what the connection seems to be and what blocking it may cost
- ✅ Monitor Only: nothing is blocked and nothing asks, while FilterWall records what your rules would have blocked, so you can tune them before they bite
- ✅ Silent mode: no alerts, with a default of allow or block that you choose; what was allowed without a rule is marked for review and becomes a rule in two clicks
- ✅ Block All: one switch that cuts every connection at once, in the window and in the menu bar, plus a pause of 5, 15 or 60 minutes that ends by itself, with the time left always in sight
- ✅ Rule tester: type an app, a host and a port and see what your rules would do and which rule decides, without opening any connection
- ✅ Rules that can never apply are flagged, each rule shows how often it was used, and a deleted rule can be brought back
- ✅ Profiles: Home, Work and Public Wi-Fi out of the box, each with its own rules, plus your own; switch in one click
- ✅ Blocklists: import files of hosts in the usual `hosts` or plain domain format and block them for every app
- ✅ Apps are recognised by their code signature, not by their name, so a renamed copy does not inherit another app's rules
- ✅ Traffic charts: data in and out over the last minute, hour and day, and the apps that talk the most
- ✅ An animated network view: your Mac in the centre, apps around it, and connections flowing in the colour of their verdict
- ✅ Timeline log with search and filters by app, host, verdict and time, and export to CSV, with or without the hosts and addresses
- ✅ Menu bar companion: protection state, a live sparkline, the latest connections, profile switch and Block All
- ✅ Guided setup that walks through enabling the system extension and the network filter
- ✅ Demo mode with simulated traffic, clearly labelled, to explore the app before the filter is enabled
- ✅ Import and export rules and profiles as JSON
- ✅ Launch at login, optional
- ✅ A short opening presentation, then straight into the dashboard
- ✅ Diagnostics: whether your rules reached the filter, what the filter has loaded, a report to copy that holds no traffic, and a button that removes the filter and its system extension
- ✅ Runtime language switch: Português (PT-PT) and English, in the sidebar and in Settings, independent of the system language
- ✅ Dark mode, Light mode and System mode
- ✅ Colour identity taken from the logo: burnt orange, amber and signal blue on near-black
- ✅ VoiceOver labels, full keyboard navigation and Reduce Motion support
- ✅ Everything stays on the Mac: no accounts, no ads and no analytics

## 🛠️ Tech Stack

| Category     | Technology                                                  |
| ------------ | ----------------------------------------------------------- |
| Language     | Swift                                                       |
| UI           | SwiftUI, Canvas and Swift Charts                            |
| Filtering    | NetworkExtension content filter, as a System Extension      |
| Architecture | Observation, with a UI-free rule engine                     |
| IPC          | XPC between the app and the extension                       |
| Storage      | JSON files in the App Group container, on device            |
| Project      | XcodeGen                                                    |
| Min. macOS   | 14.0 (Sonoma), Apple silicon and Intel                      |

## 🚀 Quick Start

### Prerequisites

- macOS 14+ with Xcode 16+
- A paid Apple Developer Program team to run the real filter: the Network Extension and System Extension entitlements are not available to free accounts. Without one, the app still builds and runs in Demo mode
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) only if you change `project.yml` (`brew install xcodegen`)

### Installation

```bash
git clone https://github.com/VidiPT89/FilterWall.git
cd FilterWall
open FilterWall.xcodeproj
```

Set your own team in `DEVELOPMENT_TEAM` in `project.yml` (then `xcodegen generate`) or under Signing & Capabilities, for both the app and the extension. Select the `FilterWall` scheme and run with `⌘R`. macOS only activates a system extension from an app inside `/Applications`; the setup guide offers to move the app there before enabling the filter.

## 📖 Usage

On first launch, the setup guide asks you to allow the system extension in **System Settings** and then to allow FilterWall to filter network content, or lets you look around in **Demo mode** first. From then on the **Dashboard** shows the protection state, the traffic of the moment and the network view. **Connections** lists every flow as it happens; click one to see its details and turn it into a rule. **Apps** sums up what each app did and sets how it is treated as a whole. **Rules** is where you add, edit, switch off and remove rules, and test a connection against them. **Log** keeps the history, with search and filters. **Blocklists** imports and manages lists of hosts.

When an app with no rule opens a connection, an alert asks you to allow or block it and for how long. If you would rather not be asked, turn on **Silent mode** and choose the default. To see what your rules would do before they block anything, start with **Monitor Only** (⇧⌘M). **Block All** stops everything until you switch it off. The menu bar icon gives you the state, the latest connections, the profiles and Block All without opening the window.

The first time the real filter is switched on it starts in Monitor Only, so nothing is cut off before you have rules. Two limits are worth knowing: a rule or blocklist for a host or domain applies when the system tells the filter the name the app asked for, which some apps that connect straight to an address never give (rules by address still apply to those); and a program whose signature names no developer is identified by where it sits on disk, so its rules stop matching if it moves.

**Settings** is where you choose Português (PT-PT) or English, Dark, Light or System appearance, the default action, alerts and notifications, launch at login, import and export rules, check in **Diagnostics** that the filter has your rules or remove it, and open the [privacy policy](PRIVACY.md): the app collects no data.

## 🧪 Testing

Run the core checks:

```bash
./scripts/test.sh
```

The checks cover rule matching (app, host, domain and subdomains, addresses and ranges, port, protocol and direction), rule priority and conflicts, temporary rules and their expiry, silent mode defaults, Block All, timed pauses, the limits on waiting connections, profiles, blocklist parsing, the log and its filters, traffic statistics, import and export, saves and that every user-facing string exists in both languages.

Run the Xcode unit and UI tests:

```bash
xcodebuild test -project FilterWall.xcodeproj -scheme FilterWall \
  -destination 'platform=macOS'
```

The UI tests start the app with `-uiTesting`, which uses a clean, separate store in English, runs in Demo mode and skips the opening presentation. They drive the real window, so macOS asks once for permission to automate the Mac. To run the unit tests alone, add `-only-testing:FilterWallTests`.

Build the app:

```bash
xcodebuild -project FilterWall.xcodeproj -scheme FilterWall \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

The real filter needs a signed build and should be checked on a Mac with the system extension enabled.

## 📄 License

Distributed under the MIT License. See [LICENSE](LICENSE) for details.

## 👨‍💻 Author

**David Arsénio Martins**

🌐 Website: [ividi.dev](https://ividi.dev/)
🐙 GitHub: [@VidiPT89](https://github.com/VidiPT89/)

## 🤝 Contributing

Issues and feature requests are welcome on the [issues page](https://github.com/VidiPT89/FilterWall/issues).

---

<p align="center">Developed by <a href="https://ividi.dev/">David Arsénio Martins</a></p>
<p align="center">If you like this project, consider giving it a ⭐</p>
