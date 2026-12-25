<div align="center">

<img src="assets/icon/app_icon.png" alt="Torrent To Seedr Logo" width="128" height="128" />

# Torrent To Seedr

**Download Torrents Safely Without Exposing Your IP Address — Standalone Multi-Account Seedr.cc Cloud Client & Ad-Free Torrent Search Engine**

*100% standalone, free & open-source on Android, Windows, and Linux — Hide your IP (zero local P2P), combine multiple Seedr accounts, stream & access your files from any device, 30-language UI, auto-updates.*

<p>
  <strong><img src="docs/flags/gb.svg" alt="EN" width="18" align="absmiddle" /> English</strong> |
  <a href="README.fr.md"><img src="docs/flags/fr.svg" alt="FR" width="18" align="absmiddle" /> Français</a> |
  <a href="README.es.md"><img src="docs/flags/es.svg" alt="ES" width="18" align="absmiddle" /> Español</a> |
  <a href="README.de.md"><img src="docs/flags/de.svg" alt="DE" width="18" align="absmiddle" /> Deutsch</a> |
  <a href="README.nl.md"><img src="docs/flags/nl.svg" alt="NL" width="18" align="absmiddle" /> Nederlands</a> |
  <a href="README.it.md"><img src="docs/flags/it.svg" alt="IT" width="18" align="absmiddle" /> Italiano</a>
</p>

[![Build & Release](https://github.com/furcy75/Torrent-To-Seedr/actions/workflows/build-release.yml/badge.svg)](https://github.com/furcy75/Torrent-To-Seedr/actions/workflows/build-release.yml)
[![Latest Release](https://img.shields.io/github/v/release/furcy75/Torrent-To-Seedr?color=22c55e&label=Version)](https://github.com/furcy75/Torrent-To-Seedr/releases/latest)
[![Total Downloads](https://img.shields.io/github/downloads/furcy75/Torrent-To-Seedr/total?color=6366f1&label=Downloads)](https://github.com/furcy75/Torrent-To-Seedr/releases)
[![Platforms](https://img.shields.io/badge/Platforms-Android%20%7C%20Windows%20%7C%20Linux-38bdf8)](#download)
[![GitHub Sponsors](https://img.shields.io/badge/Support-GitHub%20Sponsors-db2777?logo=githubsponsors&logoColor=white)](https://github.com/sponsors/furcy75)
[![License: MIT](https://img.shields.io/badge/License-MIT-94a3b8.svg)](LICENSE)

</div>

---

## 🎯 Why Torrent To Seedr Is the Ideal Way to Download Torrents Safely

Traditional torrenting exposes you to **three major risks**: your **home IP address is publicly visible** in the BitTorrent swarm, torrent websites are packed with **malicious ads and fake popups**, and `.torrent` files can hide **malware** (`Movie.mkv.exe`, `.lnk` shortcuts, RTLO spoofing).

**Torrent To Seedr** solves all three by combining an **ad-free full-catalog torrent search engine**, a **built-in anti-malware sandbox**, and **multi-account Seedr.cc cloud downloading** into one lightweight standalone app:

| Feature | Traditional BitTorrent Client | **Torrent To Seedr** |
| :--- | :--- | :--- |
| **Your IP Address** | Exposed publicly to every peer in the swarm | **Never exposed** — Seedr downloads P2P in the cloud; you only use encrypted **HTTPS** |
| **Malicious Torrent Websites** | Popups, trackers, fake "Download" buttons | **Zero browser / zero ads** — raw HTTP APIs & Keyword RSS feeds only |
| **Fake Malware Torrents** | Risk of `.exe`, `.lnk`, `.bat`, RTLO spoofing | **Isolated Anti-Malware Sandbox** inspects `.torrent` files in memory |
| **Cloud Storage Quota** | Local disk only | **Combine multiple Seedr accounts simultaneously** with live quota picker & auto-queue |
| **Access Anywhere** | Locked to the PC that downloaded it | **Cloud access from any device** (Windows, Linux, Android, VLC / mpv streaming, direct HTTPS) |
| **Server / Cost** | Needs VPN or paid seedbox setup | **100% free, open-source & standalone** — zero server to host |

---

## 📸 Screenshots

<p align="center">
  <img src="docs/screenshots/screenshot_search.jpg" alt="Torrent To Seedr — Ad-Free Search, Quick Filters & One-Click Send to Seedr" width="820" />
  <br />
  <em>Full-catalog search with persistent quick filters, posters, language flags, one-click Send to Seedr & Torrent Content inspection.</em>
</p>

<p align="center">
  <img src="docs/screenshots/screenshot_seedr_cloud.jpg" alt="Torrent To Seedr — Multi-Account Seedr Cloud, Inline Folders, VLC Video Preview & Auto-Queue" width="820" />
  <br />
  <em>Multi-account Seedr cloud manager: switch accounts, expand folders inline, stream videos in VLC/mpv, rename files & auto-start queued torrents.</em>
</p>

---

## 📦 Download

Grab the latest standalone binaries from [**GitHub Releases**](https://github.com/furcy75/Torrent-To-Seedr/releases/latest) *(built-in SHA-256 verified auto-updater included)*:

| Platform | File | Installation |
| :--- | :--- | :--- |
| **Windows** *(Installer — Auto-Update)* | [`TorrentToSeedr-Windows-Setup.exe`](https://github.com/furcy75/Torrent-To-Seedr/releases/latest/download/TorrentToSeedr-Windows-Setup.exe) | Double-click (Visual C++ DLLs bundled, silent auto-updates) |
| **Windows** *(Portable)* | [`TorrentToSeedr-Windows-Portable.zip`](https://github.com/furcy75/Torrent-To-Seedr/releases/latest/download/TorrentToSeedr-Windows-Portable.zip) | Extract and launch `safetorrent.exe` |
| **Android** *(Standalone APK)* | [`TorrentToSeedr-Android.apk`](https://github.com/furcy75/Torrent-To-Seedr/releases/latest/download/TorrentToSeedr-Android.apk) | Install the APK directly on your phone or tablet |
| **Linux** *(Ubuntu / Debian / Mint)* | [`TorrentToSeedr-Linux-amd64.deb`](https://github.com/furcy75/Torrent-To-Seedr/releases/latest/download/TorrentToSeedr-Linux-amd64.deb) | `sudo apt install ./TorrentToSeedr-Linux-amd64.deb` |
| **Linux** *(Portable)* | [`TorrentToSeedr-Linux-x64.tar.gz`](https://github.com/furcy75/Torrent-To-Seedr/releases/latest/download/TorrentToSeedr-Linux-x64.tar.gz) | Extract and run `./safetorrent` |

---

## ✨ Key Features

### 🔒 Private Cloud Downloading — Never Leak Your IP
- **Zero P2P on your device**: Seedr.cc fetches torrents on its high-speed cloud servers. Your device never joins a BitTorrent swarm and **never exposes your IP address**.
- **One-Click Direct Send**: send any **Magnet link** or **`.torrent` file** straight to Seedr without extra intermediate dialogs — or click **Torrent content** to inspect files inside the `.torrent` first.
- **Built-in Anti-Malware Sandbox**: every `.torrent` file is decoded inside an **isolated Dart Isolate**, checked for executables, scripts, NTFS ADS, Windows reserved names, path traversal, and RTLO spoofing, and rebuilt cleanly with bit-exact SHA-1 `info_hash`.

### ☁️ Multi-Account Seedr.cc Cloud & Automatic Queue
- **Use Multiple Seedr Accounts Together**: connect as many Seedr accounts as you want (Email & Password OAuth — passwords are never stored; compatible with Android Bitwarden Autofill).
- **Live Quota Picker**: before sending a torrent, see each account's free space and active transfer status at a glance.
- **Smart Auto-Queue (Error 513 + Wishlist)**: if a Seedr account is busy (code `513`), the torrent is cleanly queued in your Seedr Wishlist and **automatically starts as soon as the current download finishes**.
- **Full Cloud File Manager**: expand folders inline on click, **stream video previews directly in VLC / mpv / system player** (0 extra MB), download via encrypted HTTPS, copy direct links, **rename files and folders directly on Seedr**, download folder ZIPs, or add manual Magnet / `.torrent` files straight to the displayed account.

### 🌍 Access Your Files From Any Device
- Because everything lives in your **Seedr cloud space**, you can start a download on your **Android phone**, stream it on your **Windows or Linux PC in VLC**, or grab the encrypted HTTPS link from any browser or TV — anytime, anywhere.

### 🔎 11 Built-in Indexers + Custom Keyword RSS Feeds + 30 Languages
- **11 Ad-Free Built-in Indexers**: Knaben (1337x, TPB, TGx, RuTracker, Nyaa…), APIBay (with NFO), TorrentCSV, YTS, EZTV, BitSearch, Nyaa, SubsPlease, SolidTorrents, LimeTorrents, Internet Archive.
- **2-Step Keyword RSS Discovery**: add any custom site's RSS feed (`feed/?s={query_plus}`), test active URLs with real preview titles, and pick manually — pure HTTP, SSRF-protected, zero ads, JSON Import/Export.
- **30 Languages (including RTL)**: instant switch between English, Français, Español, Deutsch, Nederlands, Italiano, Português, Русский, Polski, Türkçe, Українська, Română, Čeština, Slovenčina, Magyar, Svenska, Norsk, Dansk, Suomi, Ελληνικά, Български, Hrvatski, Српски, العربية, עברית, 中文, 日本語, 한국어, हिन्दी, Bahasa Indonesia.
- **Automatic Update Checker**: checks GitHub Releases on startup and in Settings, with **SHA-256 verified silent auto-update** on Windows.

---

## ❓ Frequently Asked Questions (FAQ)

**How does Torrent To Seedr hide my IP address without a VPN?**
Torrent To Seedr never downloads torrents directly via BitTorrent on your device. It sends the Magnet link or `.torrent` file to **Seedr.cc**, whose cloud servers download the torrent on your behalf. You then stream or download the completed file over standard encrypted **HTTPS**, so your home IP never appears in any P2P swarm.

**Can I connect multiple Seedr.cc accounts at the same time?**
Yes. You can connect several Seedr accounts simultaneously, see their live free storage and active downloads, switch accounts in one tap, and let the built-in auto-queue start waiting Wishlist torrents automatically as soon as a slot frees up.

**Which devices and operating systems are supported?**
Torrent To Seedr runs 100% standalone on **Windows** (Installer & Portable), **Android** (APK), and **Linux** (`.deb` & `.tar.gz`), with zero server to configure. All your Seedr cloud files stay accessible from every device.

**Can I stream videos directly without downloading the whole file?**
Yes. Click **Video Preview** on any Seedr video file or folder to stream it directly in **VLC**, **mpv**, or your system media player over HTTPS.

**Is Torrent To Seedr free, ad-free, and open-source?**
Yes — 100% free, open-source under the MIT license, with zero ads, zero telemetry, and zero browser popups.

---

## 💖 Support the Project

If you enjoy using **Torrent To Seedr**, you can support ongoing development through [**GitHub Sponsors**](https://github.com/sponsors/furcy75):

[![Sponsor on GitHub](https://img.shields.io/badge/Donate-GitHub%20Sponsors-db2777?style=for-the-badge&logo=githubsponsors&logoColor=white)](https://github.com/sponsors/furcy75)

---

## 🛠️ Local Development & Build

Requirements: [Flutter 3.24+](https://docs.flutter.dev/get-started/install) (Dart 3.3+) and Python 3 + Pillow *(to generate platform icons)*.

```bash
git clone https://github.com/furcy75/Torrent-To-Seedr.git
cd Torrent-To-Seedr
flutter pub get
flutter analyze
flutter test
```
