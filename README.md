# ConfigPad

A native macOS text editor for network engineers. It understands configs, show output and syslog, and works hand in hand with [BetterTerm](https://github.com/andymerritt07/betterterm).

- **MAC addresses converted automatically** to `xx:xx:xx:xx:xx:xx`: on open, as you type and on paste. Recognizes Cisco `aabb.ccdd.eeff`, Windows `AA-BB-CC-DD-EE-FF`, HPE `aabb-ccdd-eeff`, `a:b:c:d:e:f` and bare `aabbccddeeff`. IPv6 addresses, serial numbers and hashes are left alone, and ⌘Z undoes any conversion.
- **MAC vendor lookup:** hover any MAC for its vendor (from the official IEEE registry, kept offline) and whether it's randomized or multicast
- **Config-aware coloring** for Cisco IOS-XE and 9800 configs, show output and syslog severities
- **Compare Configs:** a section-aware diff that ignores comments, blank lines and line order within a section
- **Network tools:** convert MACs to Cisco, Windows or bare format, extract every MAC or IP, subnet calculator
- **Text tools:** sort lines, sort by IP, remove duplicates, go to line, find and replace
- **Tabs**, line numbers, dark mode, plain `.txt` saving
- **With BetterTerm:** open a device's running config, captured output or a terminal selection in ConfigPad, compare with the last backup, and send config back to a device after a review step

**[Read the full help guide →](GUIDE.md)** (also in the app under Help > ConfigPad Help)

## Install or update

Paste into Terminal (Applications > Utilities > Terminal):

```bash
curl -fsSL https://raw.githubusercontent.com/andymerritt07/configpad/main/install.sh | bash
```

After that, ConfigPad checks for new versions by itself and asks before updating. It runs on macOS 13 or later, on Apple silicon and Intel.

## Build

Needs only the Xcode Command Line Tools.

```bash
./build.sh            # builds ConfigPad.app (ad-hoc signed)
./build.sh --install  # also copies it to /Applications
./build.sh --zip      # also makes ConfigPad.zip to share
./build.sh --publish  # universal build, released on GitHub; installed copies offer the update
```
