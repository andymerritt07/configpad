# ConfigPad Help Guide

ConfigPad is a text editor for the Mac built for network work. It reads like a normal plain-text editor, but it understands what's in front of it: MAC and IP addresses, Cisco-style configs, show output and syslog. It works on its own, and alongside [BetterTerm](https://github.com/andymerritt07/betterterm) for working with live devices.

**Contents**

1. [Installing and updating](#1-installing-and-updating)
2. [Opening and saving files](#2-opening-and-saving-files)
3. [MAC address conversion](#3-mac-address-conversion)
4. [MAC vendor lookup](#4-mac-vendor-lookup)
5. [Colors](#5-colors)
6. [Network tools](#6-network-tools)
7. [Comparing configs](#7-comparing-configs)
8. [Text tools](#8-text-tools)
9. [Tabs and windows](#9-tabs-and-windows)
10. [Working with BetterTerm](#10-working-with-betterterm)
11. [Keyboard shortcuts](#11-keyboard-shortcuts)
12. [Troubleshooting](#12-troubleshooting)
13. [Where your data is kept](#13-where-your-data-is-kept)

---

## 1. Installing and updating

**Install or update** by opening Terminal (Applications > Utilities > Terminal), pasting this line, and pressing Return:

```bash
curl -fsSL https://raw.githubusercontent.com/andymerritt07/configpad/main/install.sh | bash
```

It downloads the latest release, puts ConfigPad in your Applications folder and opens it. If ConfigPad is running, it's quit and replaced. Your Mac password is only asked for if the Applications folder needs it.

**Updates:** ConfigPad checks for a new version when it starts, every two hours while it's open, and when you choose **ConfigPad > Check for Updates…**. When one is available it asks first; **Update & Relaunch** installs it and reopens ConfigPad. Your documents stay open in macOS's normal way.

If you open a ConfigPad copy that's somewhere else (for example a zip in Downloads), it offers to install itself in Applications.

---

## 2. Opening and saving files

- **Open** (⌘O) opens any text file: `.txt`, `.cfg`, `.log`, files with no extension, and so on. You can also drag files onto the ConfigPad icon.
- **New** (⌘N) and **New Tab** (⌘T) start an empty document.
- **Save** (⌘S) on a new document defaults to **Untitled.txt**. Type another extension, such as `.cfg`, if you prefer.
- Files you open keep their own extension when you save them. **Save As** (⇧⌘S) offers `.txt`.
- ConfigPad saves automatically in the background, like other Mac apps, and keeps versions: **File > Revert to Saved** goes back.

Text is saved as UTF-8. Files in older encodings (Latin-1) open fine.

---

## 3. MAC address conversion

ConfigPad turns MAC addresses into the colon form `xx:xx:xx:xx:xx:xx`:

| You have | It becomes |
|---|---|
| `0050.56a1.b2c3` (Cisco) | `00:50:56:a1:b2:c3` |
| `A4-83-E7-12-34-56` (Windows) | `a4:83:e7:12:34:56` |
| `a483-e712-3456` (HPE/H3C) | `a4:83:e7:12:34:56` |
| `0:1b:63:a:b:c` (short form) | `00:1b:63:0a:0b:0c` |
| `f8ffc2aabb01` (bare) | `f8:ff:c2:aa:bb:01` |

**When it happens** (each can be switched off in the **Network** menu):

- **When you open a file.** This counts as an edit, so the converted text is what gets saved.
- **When you paste.**
- **As you type**, once you move past the address (type a space, comma or Return after it).

**What it leaves alone:**

- IPv6 addresses such as `fe80::aa:bb:cc:dd:ee:ff`
- Numbers with only digits, such as a 12-digit serial number
- Longer hex strings (hashes) and values like `0xaabbccddeeff`

**Undo:** ⌘Z right after a conversion puts the original back.

**Uppercase:** **Network > Use Uppercase MACs** gives `AA:BB:CC:DD:EE:FF` instead.

**Other formats on demand:** **Network > Convert MACs To** changes every MAC in the selection, or the whole document if nothing is selected, to Cisco (`xxxx.xxxx.xxxx`), Windows (`XX-XX-XX-XX-XX-XX`) or bare (`xxxxxxxxxxxx`). **Normalize MACs** (⇧⌘M) converts back to the colon form.

> **Writing config for a Cisco device?** IOS commands expect `aabb.ccdd.eeff`. Convert to Cisco format before pasting into a device, or turn off automatic conversion while you write. **Send to BetterTerm** does the conversion for you (see [section 10](#10-working-with-betterterm)).

---

## 4. MAC vendor lookup

**Hover** over any MAC address for a moment to see:

- The vendor, for example "Cisco Systems, Inc"
- **Locally administered – likely a randomized/private MAC** for phones and laptops using private Wi-Fi addresses, which have no vendor
- **Multicast (group) address** or **Broadcast address** where that applies

**Look Up MAC Vendor…** (⇧⌘L) with the cursor on a MAC shows it in all four formats plus the vendor, with a **Copy** button.

**Extract MAC Addresses** lists the vendor next to each address.

### Downloading the vendor database (once)

The vendor names come from the official IEEE registry. Download it once with **Network > Update MAC Vendor Database…**. It fetches about 6 MB from standards-oui.ieee.org (the MA-L, MA-M and MA-S lists) and keeps a copy on your Mac, so lookups work offline afterwards. Run it again now and then to pick up new vendors.

Until it's downloaded, hovering still shows the randomized and multicast notes.

---

## 5. Colors

ConfigPad colors what it recognizes. It works best on Cisco IOS-XE and 9800 configs and output, but helps with most network text.

| Color | What |
|---|---|
| Blue, bold | Section keywords at the start of a line: `interface`, `wlan`, `router`, `ap profile`, `vlan`, `hostname` and many more |
| Orange | Interface names: `GigabitEthernet1/0/1`, `Gi1/0/1`, `Te1/1/1`, `Vlan100`, `Po1` |
| Teal | IPv4 addresses, with or without `/prefix` |
| Purple, bold | MAC addresses (hover for the vendor) |
| Red | `shutdown`, `no` at the start of a line, and words like `down`, `failed`, `error`, `denied`, `timeout` |
| Green | Words like `up`, `connected`, `Run`, `authenticated`, `enabled` |
| Brown | Text in "quotes" |
| Indigo, bold | CLI prompts such as `WLC-01#` or `SW1(config)#` |
| Gray | Comment lines starting with `!` or `#` |
| Syslog | `%FACILITY-N-MNEMONIC` in red for severity 0–3, orange for 4, teal for 5–7 |

Colors follow light and dark mode. Very large files (over about 8 MB) open without colors so they stay fast.

---

## 6. Network tools

All in the **Network** menu. They work on the selection, or on the whole document when nothing is selected.

- **Convert MACs To / Normalize MACs:** see [section 3](#3-mac-address-conversion).
- **Extract MAC Addresses** (⌥⌘M): every MAC, once each, in colon form with its vendor, in a new tab.
- **Extract IP Addresses** (⌥⌘I): every IPv4 address, once each, in a new tab.
- **Subnet Info…** (⇧⌘I): select an address, or put the cursor on one. It accepts `10.1.4.20/22`, `10.1.4.20 255.255.252.0` or a wildcard mask like `10.1.4.20 0.0.3.255`. It shows the network, netmask, wildcard, broadcast, usable host range and host count. **Copy** puts the result on the clipboard; **Insert Below** adds it under the current line.
- **Look Up MAC Vendor…** (⇧⌘L): see [section 4](#4-mac-vendor-lookup).
- **Compare Configs…** (⌥⌘D): see [section 7](#7-comparing-configs).
- **Send to BetterTerm…** (⌥⌘P): see [section 10](#10-working-with-betterterm).

---

## 7. Comparing configs

**Network > Compare Configs…** (⌥⌘D) compares the current document with another open tab or a file you choose. Tick **"… is the older version"** if the current document is the old one. The result opens in a new tab:

```
Summary: 1 section(s) changed, 1 added, 1 removed, 2 global line(s) differ

=== Global settings
- hostname WLC-9800-01
+ hostname WLC-9800-02

=== Changed: interface GigabitEthernet1
-   description Uplink to Core
+   description Uplink to Core-B

=== Added: wlan GUEST 2 GUEST
+ wlan GUEST 2 GUEST
+   no shutdown
```

How it compares:

- Each unindented line starts a **section**, such as `interface Gi1/0/1` or `wlan CORP 1 CORP`. Indented lines belong to the section above them.
- Single-line settings (`hostname`, `ip route`, `ntp server` and so on) are grouped under **Global settings**.
- Nested blocks, such as `address-family` under `router bgp`, are tracked separately, and a changed line is labeled with the block it's in.
- **Ignored:** comment lines (`!`), blank lines, "Building configuration…", "Current configuration : … bytes", `ntp clock-period` and `end`.
- **Line order inside a section doesn't count** as a change. ACLs with sequence numbers still show reordering, because the numbers change; older numbered `access-list 101 …` lines don't.
- MAC addresses are compared regardless of notation.

Added lines are green, removed lines red, and section headers blue.

---

## 8. Text tools

- **Find** (⌘F), **Find and Replace** (⌥⌘F), **Find Next / Previous** (⌘G / ⇧⌘G), **Use Selection for Find** (⌘E). The find bar supports regular expressions and case options through its magnifying-glass menu.
- **Go to Line…** (⌘L)
- **Text > Sort Lines:** natural order, so `Gi1/0/2` comes before `Gi1/0/10`.
- **Text > Sort Lines by IP Address:** numeric order by the first IPv4 address on each line. Lines without one go to the end.
- **Text > Remove Duplicate Lines:** keeps the first copy of each line.
- **Text > Make Uppercase / Make Lowercase**
- **View > Wrap Lines** (⌥⌘W): off by default, so long config and log lines stay on one line.
- **View > Bigger / Smaller / Actual Size** (⌘= / ⌘- / ⌘0)

---

## 9. Tabs and windows

Documents open as tabs in one window.

- **New Tab:** ⌘T or the **+** at the end of the tab bar
- **Next / previous tab:** ⌃Tab / ⌃⇧Tab
- **See all tabs:** View > Show All Tabs (⇧⌘\\)
- **Move a tab to its own window:** drag it out, or Window > Move Tab to New Window
- **Put windows back together:** Window > Merge All Windows

Extracted lists, comparisons and documents from BetterTerm all open as new tabs.

---

## 10. Working with BetterTerm

[BetterTerm](https://github.com/andymerritt07/betterterm) is the SSH and serial terminal ConfigPad is built to work with. Its **Device** menu and toolbar talk to ConfigPad:

| In BetterTerm | What you get in ConfigPad |
|---|---|
| **ConfigPad** toolbar button / Device > Open ConfigPad (⌥⌘E) | A new blank document |
| Open Selection in ConfigPad (⇧⌥⌘E, or right-click) | The selected terminal text in a new document |
| Open Running Config in ConfigPad (⌥⌘R) | The device's running config |
| Capture Command Output… (⌥⌘C) | Just the output of any command |
| Compare Running Config with Last Backup (⌥⌘D) | A comparison against the newest backup |

Files that come from a device open **exactly as the device sent them**: MAC addresses are not converted, so a backup stays an accurate copy.

**Sending config to a device:** select the config in ConfigPad (or select nothing to send the whole document) and choose **Network > Send to BetterTerm…** (⌥⌘P). MAC addresses are switched to Cisco format first. BetterTerm comes forward with a **Push Config** sheet where you check the lines, pick the device session and choose whether to enter configuration mode and save afterwards. **Nothing is sent until you click Send there.**

See section 9 of the [BetterTerm guide](https://github.com/andymerritt07/betterterm/blob/main/GUIDE.md) for the device side.

---

## 11. Keyboard shortcuts

| Shortcut | Action |
|---|---|
| ⌘N / ⌘T | New document / new tab |
| ⌘O | Open |
| ⌘S / ⇧⌘S | Save / Save As |
| ⌘W | Close |
| ⌘F / ⌥⌘F | Find / Find and Replace |
| ⌘G / ⇧⌘G | Find next / previous |
| ⌘E | Use selection for Find |
| ⌘J | Jump to selection |
| ⌘L | Go to line |
| ⇧⌘M | Normalize MACs to `xx:xx:xx:xx:xx:xx` |
| ⇧⌘L | Look up MAC vendor |
| ⌥⌘M | Extract MAC addresses |
| ⌥⌘I | Extract IP addresses |
| ⇧⌘I | Subnet info |
| ⌥⌘D | Compare configs |
| ⌥⌘P | Send to BetterTerm |
| ⌘= / ⌘- / ⌘0 | Bigger / smaller / actual size |
| ⌥⌘W | Wrap lines |
| ⌃Tab / ⌃⇧Tab | Next / previous tab |
| ⌘? | This guide |

---

## 12. Troubleshooting

**A MAC address I didn't want changed was converted.**
Press ⌘Z straight away to undo it. To stop it happening, turn off **Network > Auto-Convert MACs While Typing & Pasting** and/or **Convert MACs When Opening Files**.

**A file shows as edited as soon as I open it.**
MAC addresses in it were converted on open. Undo (⌘Z) or Revert to Saved puts the original back; turn off **Convert MACs When Opening Files** to stop it.

**Hovering a MAC shows "database not downloaded".**
Choose **Network > Update MAC Vendor Database…** once (see [section 4](#4-mac-vendor-lookup)).

**"Download failed" when updating the vendor database.**
Check your internet connection and try again. The IEEE site is occasionally slow or briefly unavailable.

**Send to BetterTerm says BetterTerm isn't installed.**
Install BetterTerm from [its GitHub page](https://github.com/andymerritt07/betterterm) and open it once.

**"ConfigPad is damaged and can't be opened."**
Run `xattr -dr com.apple.quarantine /Applications/ConfigPad.app` in Terminal, or reinstall with the one-line installer.

---

## 13. Where your data is kept

| What | Where |
|---|---|
| Your documents | Wherever you save them |
| Settings (MAC options, font size, line wrap) | macOS preferences for `local.netedit` |
| MAC vendor database | `~/Library/Application Support/NetEdit/oui.tsv` |
| Text on its way to BetterTerm | `~/Library/Caches/NetEdit/Handoff`, deleted as soon as BetterTerm reads it |

(The folders are named NetEdit, ConfigPad's original name, so older settings carry over.)

**To remove ConfigPad:** quit it, drag it from Applications to the Trash, and optionally delete the two `NetEdit` folders above.
