<div align="center">

<img src="assets/icon/app_icon.png" alt="Logo Torrent To Seedr" width="128" height="128" />

# Torrent To Seedr

**Téléchargez des torrents en toute sécurité sans jamais divulguer votre IP — Client Seedr.cc multi-comptes autonome & moteur de recherche sans publicité**

*100 % autonome, gratuit et open-source sur Android, Windows et Linux — Zéro P2P local (IP protégée), multi-comptes Seedr simultanés, accès cloud depuis tous vos appareils, 30 langues, mise à jour automatique.*

<p>
  <a href="README.md"><img src="docs/flags/gb.svg" alt="EN" width="18" align="absmiddle" /> English</a> |
  <strong><img src="docs/flags/fr.svg" alt="FR" width="18" align="absmiddle" /> Français</strong> |
  <a href="README.es.md"><img src="docs/flags/es.svg" alt="ES" width="18" align="absmiddle" /> Español</a> |
  <a href="README.de.md"><img src="docs/flags/de.svg" alt="DE" width="18" align="absmiddle" /> Deutsch</a> |
  <a href="README.nl.md"><img src="docs/flags/nl.svg" alt="NL" width="18" align="absmiddle" /> Nederlands</a> |
  <a href="README.it.md"><img src="docs/flags/it.svg" alt="IT" width="18" align="absmiddle" /> Italiano</a>
</p>

[![Build & Release](https://github.com/furcy75/Torrent-To-Seedr/actions/workflows/build-release.yml/badge.svg)](https://github.com/furcy75/Torrent-To-Seedr/actions/workflows/build-release.yml)
[![Latest Release](https://img.shields.io/github/v/release/furcy75/Torrent-To-Seedr?color=22c55e&label=Version)](https://github.com/furcy75/Torrent-To-Seedr/releases/latest)
[![Téléchargements](https://img.shields.io/github/downloads/furcy75/Torrent-To-Seedr/total?color=6366f1&label=T%C3%A9l%C3%A9chargements)](https://github.com/furcy75/Torrent-To-Seedr/releases)
[![Plateformes](https://img.shields.io/badge/Plateformes-Android%20%7C%20Windows%20%7C%20Linux-38bdf8)](#téléchargement)
[![GitHub Sponsors](https://img.shields.io/badge/Soutenir-GitHub%20Sponsors-db2777?logo=githubsponsors&logoColor=white)](https://github.com/sponsors/furcy75)
[![License: MIT](https://img.shields.io/badge/Licence-MIT-94a3b8.svg)](LICENSE)

</div>

---

## 🎯 Pourquoi Torrent To Seedr est idéal pour télécharger en toute sécurité ?

Télécharger des torrents de façon classique expose à **trois risques majeurs** : votre **adresse IP personnelle est visible publiquement** sur le réseau P2P, les sites torrents regorgent de **publicités malveillantes et faux boutons**, et certains fichiers `.torrent` dissimulent des **virus** (`Film.mkv.exe`, raccourcis `.lnk`, usurpation d'extension RTLO).

**Torrent To Seedr** élimine ces risques grâce à une architecture **cloud + bac à sable 100 % autonome** :

| Critère | Client BitTorrent classique | **Torrent To Seedr** |
| :--- | :--- | :--- |
| **Confidentialité de votre IP** | Votre IP est exposée publiquement sur le réseau P2P | **IP jamais divulguée** — Seedr télécharge dans le cloud ; vous récupérez uniquement en **HTTPS chiffré** |
| **Sites piégés & publicités** | Popups, redirections, traceurs, faux liens | **Zéro navigateur, zéro publicité** — requêtes HTTP pures (11 sources + flux RSS) |
| **Faux torrents & virus** | Risque d'exécutables `.exe`, `.lnk`, `.bat`, RTLO | **Bac à sable anti-malware intégré** dans un Isolate isolé en mémoire |
| **Espace & file d'attente** | Limité à votre disque local | **Plusieurs comptes Seedr en simultané**, choix du quota libre et **lancement auto de la file d'attente** |
| **Consultation multi-supports** | Fichiers bloqués sur un seul PC | **Accès cloud depuis n'importe quel appareil** (Windows, Linux, Android, streaming VLC/mpv, HTTPS direct) |
| **Coût & infrastructure** | VPN ou seedbox payante à configurer | **100 % gratuit, open-source et autonome** — aucun serveur à installer |

---

## 📸 Aperçu de l'application

<p align="center">
  <img src="docs/screenshots/screenshot_search.jpg" alt="Torrent To Seedr — Recherche sans publicité, filtres rapides et envoi direct vers Seedr" width="820" />
  <br />
  <em>Recherche multi-sources sans publicité avec filtres mémorisés, affiches, drapeaux de langues, envoi direct vers Seedr et inspection du contenu du torrent.</em>
</p>

<p align="center">
  <img src="docs/screenshots/screenshot_seedr_cloud.jpg" alt="Torrent To Seedr — Cloud Seedr multi-comptes, dossiers dépliables, aperçu vidéo VLC et file d'attente auto" width="820" />
  <br />
  <em>Gestionnaire Seedr multi-comptes : bascule en un clic, contenu des dossiers dépliable sous le répertoire, aperçu vidéo VLC/mpv, renommage et file d'attente automatique.</em>
</p>

---

## 📦 Téléchargement

Téléchargez les binaires prêts à l'emploi depuis [**GitHub Releases**](https://github.com/furcy75/Torrent-To-Seedr/releases/latest) *(vérification et mise à jour automatique SHA-256 intégrées)* :

| Plateforme | Fichier | Installation |
| :--- | :--- | :--- |
| **Windows** *(Installateur — Auto-Update)* | [`TorrentToSeedr-Windows-Setup.exe`](https://github.com/furcy75/Torrent-To-Seedr/releases/latest/download/TorrentToSeedr-Windows-Setup.exe) | Double-clic (DLL Visual C++ incluses, mises à jour automatiques silencieuses) |
| **Windows** *(Portable)* | [`TorrentToSeedr-Windows-Portable.zip`](https://github.com/furcy75/Torrent-To-Seedr/releases/latest/download/TorrentToSeedr-Windows-Portable.zip) | Décompresser et lancer `safetorrent.exe` |
| **Android** *(APK autonome)* | [`TorrentToSeedr-Android.apk`](https://github.com/furcy75/Torrent-To-Seedr/releases/latest/download/TorrentToSeedr-Android.apk) | Installer directement l'APK sur smartphone ou tablette |
| **Linux** *(Ubuntu / Debian / Mint)* | [`TorrentToSeedr-Linux-amd64.deb`](https://github.com/furcy75/Torrent-To-Seedr/releases/latest/download/TorrentToSeedr-Linux-amd64.deb) | `sudo apt install ./TorrentToSeedr-Linux-amd64.deb` |
| **Linux** *(Portable)* | [`TorrentToSeedr-Linux-x64.tar.gz`](https://github.com/furcy75/Torrent-To-Seedr/releases/latest/download/TorrentToSeedr-Linux-x64.tar.gz) | Décompresser et exécuter `./safetorrent` |

---

## ✨ Fonctionnalités clés

### 🔒 Téléchargement sécurisé sans divulguer son IP
- **Aucun P2P depuis votre connexion** : les serveurs cloud de Seedr.cc téléchargent le torrent à votre place. Votre adresse IP personnelle n'apparaît jamais sur le réseau BitTorrent.
- **Envoi direct en un clic** : envoyez n'importe quel **lien Magnet** ou **fichier `.torrent`** directement vers Seedr sans étape intermédiaire — ou cliquez sur **Contenu du torrent** pour consulter la liste des fichiers avant téléchargement.
- **Bac à sable anti-malware intégré** : analyse en mémoire isolée qui bloque les exécutables, scripts, flux NTFS ADS, noms réservés Windows, traversées de répertoires et usurpations RTLO.

### ☁️ Multi-comptes Seedr.cc & file d'attente automatique
- **Cumulez plusieurs comptes Seedr en même temps** : connectez plusieurs comptes (Email + mot de passe OAuth, mot de passe jamais enregistré, compatible Bitwarden Autofill sur Android) et choisissez le compte selon l'espace libre en direct.
- **File d'attente intelligente (erreur 513 + Wishlist)** : si un compte est déjà occupé, le torrent est automatiquement placé en file d'attente Seedr et **se lance tout seul dès que le téléchargement précédent se termine**.
- **Gestion complète de vos fichiers cloud** : dépliez les dossiers directement en dessous du répertoire au clic, lancez un **aperçu vidéo en streaming dans VLC / mpv / lecteur système** (0 Mo supplémentaire), téléchargez en HTTPS chiffré, copiez le lien direct, **renommez vos fichiers et dossiers sur Seedr**, ou ajoutez manuellement un Magnet / `.torrent` sur le compte affiché.

### 🌍 Vos fichiers accessibles partout, sur tous vos supports
- Comme tous vos fichiers sont hébergés sur le **cloud Seedr**, vous pouvez lancer un téléchargement depuis votre **smartphone Android**, le regarder en streaming sur votre **PC Windows ou Linux avec VLC**, ou le récupérer en HTTPS depuis une tablette ou une TV, à tout moment.

### 🔎 11 sources intégrées + Flux RSS + 30 langues + Mise à jour auto
- **11 sources intégrées sans pub** : Knaben, APIBay (avec NFO), TorrentCSV, YTS, EZTV, BitSearch, Nyaa, SubsPlease, SolidTorrents, LimeTorrents, Internet Archive.
- **Flux RSS personnalisés par mot-clé** : détection en 2 étapes avec prévisualisation réelle des titres et sélection manuelle (HTTP pur, protection anti-SSRF, import/export JSON).
- **Interface en 30 langues** (dont arabe et hébreu en mode RTL) avec drapeaux vectoriels natifs.
- **Mise à jour automatique** : vérification au démarrage et dans les paramètres, avec installation silencieuse vérifiée par **SHA-256** sur Windows.

---

## ❓ Questions fréquentes (FAQ)

**Comment Torrent To Seedr protège-t-il mon adresse IP sans VPN ?**
L'application ne télécharge jamais en BitTorrent depuis votre appareil : c'est le cloud **Seedr.cc** qui télécharge le torrent sur ses serveurs. Vous récupérez ou lisez ensuite le fichier uniquement via un lien **HTTPS chiffré**, sans jamais exposer votre IP domestique.

**Puis-je utiliser plusieurs comptes Seedr en même temps ?**
Oui. Vous pouvez connecter plusieurs comptes Seedr simultanément dans la même interface, voir leur espace libre en temps réel et laisser la file d'attente automatique enchaîner vos téléchargements.

**Sur quels appareils puis-je consulter mes fichiers ?**
Sur tous vos supports : **Windows**, **Linux**, **Android** (via l'application ou VLC/mpv en streaming direct), ou depuis n'importe quel navigateur grâce aux liens HTTPS directs.

**Le logiciel est-il gratuit et open-source ?**
Oui, 100 % gratuit, open-source (licence MIT), sans publicité et sans suivi.

---

## 💖 Soutenir le projet

[![Soutenir sur GitHub](https://img.shields.io/badge/Faire%20un%20don-GitHub%20Sponsors-db2777?style=for-the-badge&logo=githubsponsors&logoColor=white)](https://github.com/sponsors/furcy75)
