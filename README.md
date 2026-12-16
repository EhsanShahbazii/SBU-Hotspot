<div align="center">
  <img src="docs/banner.png" alt="SBU Hotspot Banner" width="100%" />

  <h1>SBU Hotspot (Beheshti Wi-Fi)</h1>
  <p>
    <strong>Automatic campus portal sign-in, connection watchdog, and VPN-aware macOS menu bar utility for Shahid Beheshti University.</strong>
  </p>

  <p>
    <img src="https://img.shields.io/badge/macOS-14.0%2B-000000?style=for-the-badge&logo=apple&logoColor=white" alt="macOS 14.0+" />
    <img src="https://img.shields.io/badge/Swift-AppKit%20%2B%20WebKit-F05138?style=for-the-badge&logo=swift&logoColor=white" alt="Swift" />
    <img src="https://img.shields.io/badge/React-19-61DAFB?style=for-the-badge&logo=react&logoColor=black" alt="React 19" />
    <img src="https://img.shields.io/badge/Shell-Bash%20CLI-4EAA25?style=for-the-badge&logo=gnubash&logoColor=white" alt="Bash CLI" />
  </p>
</div>

---

## Overview

**SBU Hotspot** keeps your Mac seamlessly connected to the Shahid Beheshti University (`hotspot.sbu.ac.ir`) captive portal. It runs quietly in the macOS menu bar—or standalone via the English-only Bash CLI—handling session recovery, scheduled nightly resets, and safe VPN pause/resume cycles without ever storing plaintext passwords on disk.

---

## Live Demo

<div align="center">
  <img src="docs/demo.gif" alt="SBU Hotspot Interactive Walkthrough" width="380" />
  <p><em>Walking through Status, Usage, Assistant, and Settings across Light/Dark themes and Persian (RTL) / English (LTR) layouts.</em></p>
</div>

---

## Screenshots

<table>
  <tr>
    <td align="center">
      <img src="docs/status-fa.png" alt="Status View (Persian Light)" width="240" /><br />
      <sub><strong>Status · Persian (Light)</strong></sub>
    </td>
    <td align="center">
      <img src="docs/usage-fa.png" alt="Usage View (Persian Light)" width="240" /><br />
      <sub><strong>Usage &amp; Hourly Chart · Persian (Light)</strong></sub>
    </td>
    <td align="center">
      <img src="docs/assistant-fa.png" alt="Assistant View (Persian Light)" width="240" /><br />
      <sub><strong>Assistant · Persian (Light)</strong></sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="docs/assistant-en.png" alt="Assistant View (English Dark)" width="240" /><br />
      <sub><strong>Assistant · English (Dark)</strong></sub>
    </td>
    <td align="center">
      <img src="docs/settings-dark.png" alt="Settings View (Persian Dark)" width="240" /><br />
      <sub><strong>Settings · Persian (Dark)</strong></sub>
    </td>
    <td align="center">
      <img src="docs/status-en.png" alt="Status View (English Dark)" width="240" /><br />
      <sub><strong>Status · English (Dark)</strong></sub>
    </td>
  </tr>
</table>

---

## Key Features

- **Autonomous Portal Watchdog** — Detects captive portal drops or internet loss and automatically re-authenticates with configurable check intervals and login delays.
- **Scheduled Nightly Reset** — Performs a clean logout/login cycle at a chosen 24-hour local time (default `00:00`) to keep long-running sessions fresh.
- **VPN-Aware Pause & Restore** — Automatically detects active **Happ** or built-in **macOS VPN** profiles (`scutil --nc`), pauses them before touching the campus portal, and reconnects them once login succeeds. Supports custom executable VPN helpers (`status`, `stop`, `start`).
- **IBSng Usage & Session Dashboard** — Displays current and reserve deposit credit, a 24-hour hourly usage bar chart, and active online sessions with a *"This Mac"* badge and per-session disconnect.
- **Local Archive & Detailed Reports** — Incrementally syncs connection logs and credit change history to a per-account local archive (`~/Library/Application Support/SBU Hotspot/`), supporting date-range filtering, pagination, and expandable session details.
- **Privacy-Preserving AI Usage Assistant** — Dedicated **Assistant** tab with quick prompts and Markdown responses. Uses AvalAI (`gpt-4.1-nano`) solely to parse your Persian or English question into a structured date/metric query while computing all answers locally from your Mac's archive.
- **Live Telemetry** — Displays real-time Wi-Fi download/upload throughput via `sysctl` interface counters, portal session volume & duration, campus/public IP (click to copy), and live `1.1.1.1` ping latency.
- **macOS Liquid Glass UI** — Native `NSGlassEffectView` (macOS 26+) / `NSVisualEffectView` popover hosting a React 19 + Glisse interface with System/Light/Dark themes and full RTL Persian / LTR English support.
- **Keychain-Backed Security** — Credentials and your optional AvalAI API key are stored securely in macOS Keychain (`ir.ac.sbu.hotspot.cli`) and never written to config files or logs.
- **Standalone English CLI** — Use `./scripts/sbu-hotspot.sh` directly in Terminal or headless workflows without launching the GUI.

---

## Project Structure

```text
SBU-Hotspot/
├── app/
│   ├── Resources/
│   │   └── Hotspot-Info.plist          # Bundle metadata & LSUIElement config
│   └── Sources/
│       ├── App/
│       │   ├── AppDelegate.swift       # Status bar item, menu, popover & lifecycle
│       │   └── HotspotApp.swift        # @main entry point & login-item flags
│       ├── Models/
│       │   └── Preferences.swift       # Persistent settings & CLI argument builder
│       ├── Services/
│       │   ├── ConsumptionService.swift # IBSng RPC client, session control & local archive
│       │   ├── Monitor.swift            # Worker process bridge, traffic, ping & IP
│       │   └── UsageAssistant.swift     # Natural-language query parser (AvalAI)
│       └── UI/
│           ├── AnchoredWindow.swift     # Borderless non-activating popover panel
│           └── GlassPanel.swift         # WKWebView bridge, glass container & tests
├── panel/
│   ├── panel.html                       # Strict CSP WebView host document
│   └── src/
│       ├── App.jsx                      # Main panel state, 4-tab router & message handler
│       ├── main.jsx                     # React root entry point
│       ├── components/
│       │   ├── Common.jsx               # Shared Row, Switch, Segments & AnimatedValue
│       │   ├── ConsumptionAssistant.jsx # AI usage assistant chat & prompt cards
│       │   ├── ConsumptionPage.jsx      # Credit, 24h hourly chart & active sessions
│       │   ├── ConsumptionReports.jsx   # Filterable connection & credit history reports
│       │   ├── Icons.jsx                # Inline SVG glyphs
│       │   ├── SettingsPage.jsx         # Settings tab UI, Keychain account & API key
│       │   └── StatusPage.jsx           # Live status, traffic, IP & ping UI
│       ├── i18n/
│       │   └── translations.js          # Persian/English dictionary & options
│       ├── styles/
│       │   └── panel.css                # Liquid Glass layout & theme variables
│       └── utils/
│           ├── bridge.js                # WebKit message handler bridge
│           └── format.js                # Byte rate, credit, duration & digit formatters
├── scripts/
│   ├── build-app.sh                    # Builds panel bundle, compiles Swift & codesigns
│   ├── sbu-hotspot.sh                  # English-only CLI entrypoint
│   └── lib/
│       ├── common.sh                   # Error handling, digit normalization & usage
│       ├── keychain.sh                 # macOS Keychain credential read/write
│       ├── monitor.sh                  # Reconnect & continuous watchdog loop
│       ├── portal.sh                   # Portal login, logout & stats parser
│       └── vpn.sh                      # Happ, macOS VPN & custom helper control
├── assets/fonts/Kalameh/               # Typography assets
├── docs/                               # Banner, screenshots & demo GIF
└── package.json                        # esbuild & React dependencies
```

---

## Getting Started

### Prerequisites

- **macOS 14.0+** (Apple Silicon or Intel)
- **Xcode Command Line Tools** (`swiftc`, `codesign`, `ditto`)
- **Node.js & npm** (for bundling the React panel with `esbuild`)

### Build & Install the Menu Bar App

```bash
git clone https://github.com/EhsanShahbazii/SBU-Hotspot.git
cd SBU-Hotspot
npm install
./scripts/build-app.sh
```

To build and install directly into `~/Applications/SBU Hotspot.app` and register Launch at Login:

```bash
./scripts/build-app.sh --install
```

To run the built-in UI preview and automated verification suites (see [docs/OFFLINE-DEVELOPMENT.md](docs/OFFLINE-DEVELOPMENT.md) for offline browser mocking):

```bash
"./build/SBU Hotspot.app/Contents/MacOS/SBUHotspot" --preview --show
"./build/SBU Hotspot.app/Contents/MacOS/SBUHotspot" --preview --verify-panel
"./build/SBU Hotspot.app/Contents/MacOS/SBUHotspot" --preview --verify-reports
```

---

## CLI Usage

All Bash scripts and CLI commands are strictly in English:

```bash
# Save or update your SBU username and password in macOS Keychain
./scripts/sbu-hotspot.sh setup

# Sign in once (default action when no command is passed)
./scripts/sbu-hotspot.sh login

# Sign out from the campus portal
./scripts/sbu-hotspot.sh logout

# Start continuous monitoring with default daily reset at 00:00
./scripts/sbu-hotspot.sh monitor

# Custom schedule, wait delay, check interval, or custom VPN helper
./scripts/sbu-hotspot.sh monitor --reset-at 04:00 --delay 15 --interval 5
./scripts/sbu-hotspot.sh monitor --no-schedule --vpn-helper /path/to/vpn-helper

# Show help
./scripts/sbu-hotspot.sh help
```

### CLI Options

| Flag | Description | Default |
| :--- | :--- | :--- |
| `--reset-at HH:MM` | Daily logout/login reset time (24-hour local time) | `00:00` |
| `--delay SECONDS` | Wait time between logout and login (`0`–`3600`) | `15` |
| `--interval SECONDS` | Connection health check interval (`1`–`3600`) | `5` |
| `--no-schedule` | Disable daily reset; only recover on disconnect | `false` |
| `--vpn-helper PATH` | Path to a custom executable supporting `status`, `stop`, `start` | Auto-detect |

---

## Security & Privacy

- **Zero Plaintext Storage:** Credentials and your AvalAI API key are stored inside your macOS Keychain (`ir.ac.sbu.hotspot.cli`) via `/usr/bin/security`.
- **Local-First Usage Assistant:** Only your question and Tehran date context are sent to AvalAI to parse the query intent; your IBSng archive, credit balance, and account ID never leave your Mac.
- **Direct Portal Requests:** All captive portal calls use `--noproxy '*'` to bypass local proxies and reach `hotspot.sbu.ac.ir` directly.
- **No Telemetry:** No analytics, crash reporters, or third-party tracking.

---

<div align="center">
  <sub>Built for Shahid Beheshti University students &amp; researchers.</sub>
</div>
