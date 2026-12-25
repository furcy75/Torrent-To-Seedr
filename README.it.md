<div align="center">

<img src="assets/icon/app_icon.png" alt="Torrent To Seedr Logo" width="128" height="128" />

# Torrent To Seedr

**Motore di ricerca Torrent autonomo (catalogo completo) con estrattore siti personalizzati, Sandbox anti-malware e supporto multi-account Seedr.cc**

*100% autonomo su Android, Windows e Linux — Nessun server, nessuna pubblicità, nessun browser insicuro, interfaccia in 30 lingue.*

<p>
  <a href="README.md"><img src="docs/flags/gb.svg" alt="EN" width="18" align="absmiddle" /> English</a> |
  <a href="README.fr.md"><img src="docs/flags/fr.svg" alt="FR" width="18" align="absmiddle" /> Français</a> |
  <a href="README.es.md"><img src="docs/flags/es.svg" alt="ES" width="18" align="absmiddle" /> Español</a> |
  <a href="README.de.md"><img src="docs/flags/de.svg" alt="DE" width="18" align="absmiddle" /> Deutsch</a> |
  <a href="README.nl.md"><img src="docs/flags/nl.svg" alt="NL" width="18" align="absmiddle" /> Nederlands</a> |
  <strong><img src="docs/flags/it.svg" alt="IT" width="18" align="absmiddle" /> Italiano</strong>
</p>

[![Build & Release](https://github.com/furcy75/Torrent-To-Seedr/actions/workflows/build-release.yml/badge.svg)](https://github.com/furcy75/Torrent-To-Seedr/actions/workflows/build-release.yml)
[![Latest Release](https://img.shields.io/github/v/release/furcy75/Torrent-To-Seedr?color=22c55e&label=Versione)](https://github.com/furcy75/Torrent-To-Seedr/releases/latest)
[![Download](https://img.shields.io/github/downloads/furcy75/Torrent-To-Seedr/total?color=6366f1&label=Download)](https://github.com/furcy75/Torrent-To-Seedr/releases)
[![Platforms](https://img.shields.io/badge/Piattaforme-Android%20%7C%20Windows%20%7C%20Linux-38bdf8)](#download)
[![GitHub Sponsors](https://img.shields.io/badge/Sostieni-GitHub%20Sponsors-db2777?logo=githubsponsors&logoColor=white)](https://github.com/sponsors/furcy75)
[![License: MIT](https://img.shields.io/badge/Licenza-MIT-94a3b8.svg)](LICENSE)

</div>

---

## 🎯 Perché Torrent To Seedr?

**Torrent To Seedr** elimina i rischi delle pagine web piene di pubblicità malevole e dei falsi file `.torrent` grazie a un'architettura **100% locale e autonoma**:

- **Nessun server necessario**: funziona completamente in autonomia su Android, Windows e Linux.
- **Nessuna WebView / nessun browser**: effettua solo richieste HTTP dirette (API JSON / RSS XML).
- **Sandbox anti-malware integrata**: analizza ogni `.torrent` in memoria dentro un **Dart Isolate isolato** (blocca `.exe`, `.lnk`, `.bat`, RTLO, `../`, archivi protetti da password) e ricostruisce un `.torrent` pulito.
- **Interfaccia in 30 lingue**: passa istantaneamente tra **30 lingue** (tra cui Italiano, Inglese, Francese, Spagnolo, Tedesco, Portoghese, Polacco, Russo, Turco, Arabo RTL, Cinese, Giapponese, Coreano e Hindi) cliccando sulla bandiera accanto alle Impostazioni.

---


---

## 📸 Screenshots

<p align="center">
  <img src="docs/screenshots/screenshot_search.jpg" alt="Torrent To Seedr Search" width="820" />
</p>
<p align="center">
  <img src="docs/screenshots/screenshot_seedr_cloud.jpg" alt="Torrent To Seedr Cloud" width="820" />
</p>

---

## 📦 Download

Scarica l'ultima versione da [**GitHub Releases**](https://github.com/furcy75/Torrent-To-Seedr/releases/latest):

| Piattaforma | File | Installazione |
| :--- | :--- | :--- |
| **Android** *(autonomo)* | [`TorrentToSeedr-Android.apk`](https://github.com/furcy75/Torrent-To-Seedr/releases/latest/download/TorrentToSeedr-Android.apk) | Installa l'APK direttamente sul dispositivo |
| **Windows** *(Installer)* | [`TorrentToSeedr-Windows-Setup.exe`](https://github.com/furcy75/Torrent-To-Seedr/releases/latest/download/TorrentToSeedr-Windows-Setup.exe) | Doppio clic (DLL Visual C++ incluse) |
| **Windows** *(Portatile)* | [`TorrentToSeedr-Windows-Portable.zip`](https://github.com/furcy75/Torrent-To-Seedr/releases/latest/download/TorrentToSeedr-Windows-Portable.zip) | Estrai e avvia `safetorrent.exe` |
| **Linux** *(Ubuntu / Debian / Mint)* | [`TorrentToSeedr-Linux-amd64.deb`](https://github.com/furcy75/Torrent-To-Seedr/releases/latest/download/TorrentToSeedr-Linux-amd64.deb) | `sudo apt install ./TorrentToSeedr-Linux-amd64.deb` |
| **Linux** *(Portatile)* | [`TorrentToSeedr-Linux-x64.tar.gz`](https://github.com/furcy75/Torrent-To-Seedr/releases/latest/download/TorrentToSeedr-Linux-x64.tar.gz) | Estrai e avvia `./safetorrent` |

---

## ✨ Funzionalità principali

- **Ricerca informazioni e Ricerca Torrent separate**: cerca prima la scheda Film/Serie (opzionale — AlloCiné, Wikidata, TVMaze, IMDb), clicca su un titolo nella lingua desiderata per compilare la **Ricerca Torrent** e modificala liberamente prima di avviare la ricerca.
- **Filtri rapidi, bandiere nei risultati e Visualizzatore NFO sicuro**: seeder attivi, dimensione massima, risoluzione, codec (`H.264 / x264`, `x265`, `HDR`), esclusione CAM/TS predefinita, bandiere vettoriali quando le lingue sono rilevate nei risultati e NFO in testo semplice.
- **Integrazione Seedr.cc (uno o più account)**: accesso con **Email e Password** (viene salvato solo il token OAuth, mai la password), selettore manuale con **spazio libero + indicatore di download in corso**, e **avviso discreto «File scaricato»** (senza dettagli del file) al termine di un trasferimento.
- **11 fonti integrate (catalogo completo) + Siti personalizzati + Torznab**: Knaben, APIBay, TorrentCSV, YTS (multi-mirror), EZTV, BitSearch, Nyaa, SubsPlease, SolidTorrents, LimeTorrents, Internet Archive (film, serie, anime, musica, libri, software...), più **Siti web personalizzati** in ⚙️ Impostazioni (URL con `{query}`, estrazione HTML/CSS/RSS/JSON, modalità 2 fasi, pulsante Testa, Importa/Esporta JSON) e Jackett/Prowlarr.

---

## 💖 Sostieni il progetto

**Torrent To Seedr** è gratuito, open-source e senza pubblicità. Puoi sostenerne lo sviluppo tramite [**GitHub Sponsors**](https://github.com/sponsors/furcy75).

[![Sponsorizza su GitHub](https://img.shields.io/badge/Dona-GitHub%20Sponsors-db2777?style=for-the-badge&logo=githubsponsors&logoColor=white)](https://github.com/sponsors/furcy75)

---

## ⚖️ Avviso legale e Licenza

Torrent To Seedr è uno strumento tecnico per la ricerca e la verifica dei metadati BitTorrent (`.torrent`). Non ospita alcun contenuto protetto da copyright. Distribuito con licenza **MIT** — vedi [LICENSE](LICENSE).
