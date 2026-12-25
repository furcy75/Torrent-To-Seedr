import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:safetorrent/models/safety_report.dart';
import 'package:safetorrent/models/torrent_result.dart';
import 'package:safetorrent/sandbox/bencode.dart';

/// Anti-malware `.torrent` inspector and clean rebuilder.
///
/// Inspects every single file declared inside `info` and blocks:
/// - Executables, scripts, installers, shortcuts, disk images, macro documents
/// - Double-extension spoofing (`Movie.mkv.exe`) and trailing space/dot tricks
/// - Unicode Right-To-Left Override (RTLO `\u202e`) filename spoofing
/// - Path traversal (`..`, absolute paths, Windows drive letters, control chars)
/// - Optional blocking of password-scam archives (`.zip`, `.rar`, `.7z`)
/// - Fake torrents containing zero video files (in strict video mode)
///
/// Rebuilds a minimal clean `.torrent` keeping only valid `announce`,
/// `announce-list`, and the bit-exact `info` dictionary (preserving SHA-1 info_hash).
class TorrentSanitizer {
  static const Set<String> blockedExtensions = {
    // Windows executables & installers
    '.exe', '.msi', '.msp', '.msix', '.appx', '.appxbundle', '.com', '.scr',
    '.pif', '.bat', '.cmd', '.cpl', '.dll', '.sys', '.drv', '.ocx', '.inf',
    '.reg', '.msc', '.application', '.diagcab', '.gadget', '.scf', '.theme',
    // Shortcuts & launchers
    '.lnk', '.url', '.website', '.desktop', '.webloc', '.library-ms',
    '.searchconnector-ms', '.settingcontent-ms',
    // Scripts & runtimes
    '.vbs', '.vbe', '.vb', '.wsc', '.js', '.jse', '.wsf', '.wsh', '.ps1',
    '.psm1', '.psd1', '.ps1xml', '.hta', '.jar', '.jnlp', '.py', '.pyw',
    '.rb', '.pl', '.php', '.sh', '.bash', '.zsh', '.csh', '.ksh', '.crx',
    // Mobile / desktop packages
    '.apk', '.ipa', '.dmg', '.pkg', '.app', '.deb', '.rpm',
    '.appimage', '.run', '.bin', '.elf',
    // Disk images & help files
    '.iso', '.img', '.vhd', '.vhdx', '.chm', '.cab',
    // Macro office docs & active web pages
    '.docm', '.xlsm', '.pptm', '.dotm', '.xll', '.xlam', '.ppam', '.sldm',
    '.html', '.htm', '.mht', '.xhtml', '.shtml', '.svg', '.swf',
  };

  static const Set<String> archiveExtensions = {
    '.zip', '.rar', '.7z', '.tar', '.gz', '.bz2', '.xz', '.tgz', '.z',
  };

  static const Set<String> videoExtensions = {
    '.mkv', '.mp4', '.avi', '.mov', '.m4v', '.webm', '.ts', '.m2ts',
    '.mts', '.mpg', '.mpeg', '.ogv', '.ogm', '.flv', '.wmv', '.vob',
  };

  static const Set<String> subtitleExtensions = {
    '.srt', '.sub', '.idx', '.ass', '.ssa', '.vtt', '.sup', '.smi',
  };

  static const Set<String> benignMetadataExtensions = {
    '.nfo', '.txt', '.jpg', '.jpeg', '.png', '.webp', '.sfv', '.md5',
  };

  static const Set<String> allowedTrackerSchemes = {
    'http', 'https', 'udp', 'ws', 'wss',
  };

  static const Set<int> bidiControlRunes = {
    0x061C, 0x200B, 0x200C, 0x200D, 0x200E, 0x200F,
    0x2028, 0x2029,
    0x202A, 0x202B, 0x202C, 0x202D, 0x202E,
    0x2060, 0x2066, 0x2067, 0x2068, 0x2069,
    0xFEFF,
  };

  static const Set<String> windowsReservedNames = {
    'CON', 'PRN', 'AUX', 'NUL',
    'COM1', 'COM2', 'COM3', 'COM4', 'COM5', 'COM6', 'COM7', 'COM8', 'COM9',
    'LPT1', 'LPT2', 'LPT3', 'LPT4', 'LPT5', 'LPT6', 'LPT7', 'LPT8', 'LPT9',
  };

  static const int maxSingleFileBytes = 1 << 50;

  static final List<RegExp> suspiciousNamePatterns = [
    RegExp(r'\bcodec[\s._-]*(required|install|setup|pack)\b', caseSensitive: false),
    RegExp(r'\bpassword[\s._-]*(\.txt|here|read)\b', caseSensitive: false),
    RegExp(r'\bread[\s._-]*me[\s._-]*to[\s._-]*watch\b', caseSensitive: false),
  ];

  static final RegExp _winDrivePattern = RegExp(r'^[A-Za-z]:');

  static SandboxExecutionResult inspectAndSanitize(
    Uint8List rawBytes, {
    bool strictVideoOnly = true,
    bool blockArchives = true,
    String sandboxMode = 'Isolate mémoire isolé',
  }) {
    late final DecodedTorrentRoot decoded;
    try {
      decoded = Bencode.decodeWithInfoBytes(rawBytes);
    } catch (e) {
      final detail = e is BencodeException ? e.message : '$e';
      return SandboxExecutionResult(
        report: SafetyReport(
          status: SafetyStatus.blocked,
          safeToDownload: false,
          blockedReasons: ['Fichier .torrent invalide ou corrompu : $detail'],
          sandboxMode: sandboxMode,
        ),
      );
    }

    final root = decoded.root;
    final rawInfoBytes = decoded.rawInfoBytes;
    final info = root['info'] as Map<String, Object?>;
    final infoHash = sha1.convert(rawInfoBytes).toString().toLowerCase();

    final rawName = info['name.utf-8'] ?? info['name'];
    if (rawName is! Uint8List || rawName.isEmpty) {
      return SandboxExecutionResult(
        report: SafetyReport(
          status: SafetyStatus.blocked,
          safeToDownload: false,
          infoHash: infoHash,
          blockedReasons: ['Champ "info.name" absent ou invalide'],
          sandboxMode: sandboxMode,
        ),
      );
    }

    final pieceLength = info['piece length'];
    final pieces = info['pieces'];
    if (pieceLength is! int || pieceLength <= 0) {
      return SandboxExecutionResult(
        report: SafetyReport(
          status: SafetyStatus.blocked,
          safeToDownload: false,
          infoHash: infoHash,
          blockedReasons: ['Champ "piece length" invalide'],
          sandboxMode: sandboxMode,
        ),
      );
    }
    if (pieces is! Uint8List || pieces.isEmpty || pieces.length % 20 != 0) {
      return SandboxExecutionResult(
        report: SafetyReport(
          status: SafetyStatus.blocked,
          safeToDownload: false,
          infoHash: infoHash,
          blockedReasons: ['Champ "pieces" (empreintes SHA-1 des blocs) invalide'],
          sandboxMode: sandboxMode,
        ),
      );
    }

    final blockedReasons = <String>[];
    final warnings = <String>[];
    final entries = <TorrentFileEntry>[];

    final torrentName = _decodeText(rawName, blockedReasons);
    final altName = info['name'];
    if (info['name.utf-8'] != null &&
        altName is Uint8List &&
        _decodeText(altName, blockedReasons) != torrentName) {
      blockedReasons.add('Les champs "name" et "name.utf-8" divergent (contournement possible)');
    }

    final rootNameErr = _validateSegments([torrentName]);
    if (rootNameErr != null) {
      blockedReasons.add('Nom racine dangereux : $rootNameErr');
    } else {
      final rootExt = _extractExtension(torrentName);
      if (blockedExtensions.contains(rootExt)) {
        blockedReasons.add(
          'Extension dangereuse interdite sur le nom racine ($rootExt) : ${_displayText(torrentName)}',
        );
      } else if (blockArchives && archiveExtensions.contains(rootExt)) {
        blockedReasons.add(
          'Archive interdite sur le nom racine ($rootExt) : ${_displayText(torrentName)}',
        );
      }
    }

    // Reject ambiguous .torrent files declaring BOTH multi-file ("files") and
    // single-file ("length") structures (client parser differential bypass).
    if (info.containsKey('files') && info.containsKey('length')) {
      blockedReasons.add(
        'Structure info ambiguë : "files" et "length" présents simultanément (bloqué)',
      );
    }

    final rawFiles = <(List<String>, int)>[];
    final infoFiles = info['files'];
    if (infoFiles is List) {
      for (final fObj in infoFiles) {
        if (fObj is! Map<String, Object?>) {
          blockedReasons.add('Entrée de fichier malformée dans info.files');
          continue;
        }
        final fLen = fObj['length'];
        final fPath = fObj['path.utf-8'] ?? fObj['path'];
        if (fLen is! int || fLen < 0 || fLen > maxSingleFileBytes || fPath is! List) {
          blockedReasons.add('Métadonnées de fichier invalides dans info.files');
          continue;
        }
        final segs = _decodeSegments(fPath, blockedReasons);
        if (segs == null) continue;
        // Clients may read either field: both variants must agree.
        final altPath = fObj['path'];
        if (fObj['path.utf-8'] != null && altPath is List) {
          final altSegs = _decodeSegments(altPath, blockedReasons);
          if (altSegs == null || altSegs.join('/') != segs.join('/')) {
            blockedReasons.add(
              'Les champs "path" et "path.utf-8" divergent : ${segs.join('/')}',
            );
            continue;
          }
        }
        rawFiles.add((segs, fLen));
      }
    } else if (info['length'] is int) {
      final fLen = info['length'] as int;
      if (fLen < 0 || fLen > maxSingleFileBytes) {
        blockedReasons.add('Taille de fichier invalide');
      } else {
        rawFiles.add(([torrentName], fLen));
      }
    } else {
      blockedReasons.add('Aucun fichier déclaré dans le dictionnaire info');
    }

    var totalSize = 0;
    var videoCount = 0;

    for (final (segments, sizeBytes) in rawFiles) {
      if (sizeBytes > maxSingleFileBytes - totalSize) {
        blockedReasons.add('Taille totale déclarée incohérente (dépassement de capacité)');
        break;
      }
      totalSize += sizeBytes;
      final rawRelPath = segments.join('/');
      // Never display raw bidi/control characters coming from the torrent.
      final relPath = _displayText(rawRelPath);
      final pathErr = _validateSegments(segments);
      final fileName = segments.isNotEmpty ? segments.last : '';
      final ext = _extractExtension(fileName);
      // A dangerous extension on any *directory* segment (e.g. "x.lnk/…",
      // "Evil.app/…") is as suspicious as on the file itself.
      String? dirExt;
      for (var i = 0; i < segments.length - 1; i++) {
        final de = _extractExtension(segments[i]);
        if (blockedExtensions.contains(de)) {
          dirExt = de;
          break;
        }
      }

      String? flaggedReason;
      FileCategory category;

      if (pathErr != null) {
        category = FileCategory.blocked;
        flaggedReason = pathErr;
        blockedReasons.add('$relPath : $pathErr');
      } else if (dirExt != null) {
        category = FileCategory.blocked;
        flaggedReason = 'Dossier à extension dangereuse ($dirExt)';
        blockedReasons.add('Dossier exécutable/script bloqué : $relPath');
      } else if (blockedExtensions.contains(ext)) {
        category = FileCategory.blocked;
        flaggedReason = 'Extension dangereuse interdite ($ext)';
        blockedReasons.add('Fichier exécutable/script bloqué : $relPath');
      } else if (blockArchives && archiveExtensions.contains(ext)) {
        category = FileCategory.blocked;
        flaggedReason = 'Archive potentiellement piégée bloquée ($ext)';
        blockedReasons.add('Archive bloquée par sécurité : $relPath');
      } else if (videoExtensions.contains(ext)) {
        category = FileCategory.video;
        videoCount++;
      } else if (subtitleExtensions.contains(ext)) {
        category = FileCategory.subtitle;
      } else if (benignMetadataExtensions.contains(ext)) {
        category = FileCategory.metadata;
        for (final pat in suspiciousNamePatterns) {
          if (pat.hasMatch(fileName)) {
            flaggedReason = 'Nom de fichier potentiellement trompeur';
            warnings.add('Fichier texte suspect détecté : $relPath');
            break;
          }
        }
      } else {
        category = FileCategory.unknown;
        if (strictVideoOnly) {
          flaggedReason =
              'Extension non reconnue en mode strict (${ext.isEmpty ? 'sans extension' : ext})';
          warnings.add('Extension inhabituelle : $relPath');
        }
      }

      if (entries.length < 200) {
        entries.add(
          TorrentFileEntry(
            path: relPath,
            sizeBytes: sizeBytes,
            extension: ext,
            category: category,
            flaggedReason: flaggedReason,
          ),
        );
      }
    }

    if (videoCount == 0 && blockedReasons.isEmpty) {
      if (strictVideoOnly) {
        blockedReasons.add(
          'Aucun fichier vidéo (.mkv, .mp4, .avi...) trouvé dans ce torrent — probablement un faux torrent.',
        );
      } else {
        warnings.add('Aucun fichier vidéo détecté dans ce torrent.');
      }
    }

    if (totalSize > 0 && totalSize < 15 * 1024 * 1024 && videoCount > 0) {
      final mb = (totalSize / (1024 * 1024)).toStringAsFixed(1);
      warnings.add('Taille totale très faible ($mb Mo) pour un film complet.');
    }

    if (blockedReasons.isNotEmpty) {
      return SandboxExecutionResult(
        report: SafetyReport(
          status: SafetyStatus.blocked,
          safeToDownload: false,
          infoHash: infoHash,
          torrentName: torrentName,
          totalSizeBytes: totalSize,
          fileCount: rawFiles.length,
          videoFileCount: videoCount,
          files: entries,
          blockedReasons: blockedReasons,
          warnings: warnings,
          sandboxMode: sandboxMode,
        ),
      );
    }

    final (sanitizedBytes, removedFields) = _rebuildCleanTorrent(root, rawInfoBytes);
    final status = warnings.isNotEmpty ? SafetyStatus.warning : SafetyStatus.safe;

    return SandboxExecutionResult(
      report: SafetyReport(
        status: status,
        safeToDownload: true,
        infoHash: infoHash,
        torrentName: torrentName,
        totalSizeBytes: totalSize,
        fileCount: rawFiles.length,
        videoFileCount: videoCount,
        files: entries,
        warnings: warnings,
        sanitizedFieldsRemoved: removedFields,
        sandboxMode: sandboxMode,
      ),
      sanitizedBytes: sanitizedBytes,
    );
  }

  /// Strict UTF-8 decode: malformed bytes are reported instead of silently
  /// replaced (the inspected name must equal the bytes a client will use).
  static String _decodeText(Uint8List bytes, List<String> blockedReasons) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      blockedReasons.add('Nom de fichier avec encodage UTF-8 invalide (contournement possible)');
      return utf8.decode(bytes, allowMalformed: true);
    }
  }

  /// Decodes a bencoded `path` list; every element MUST be a byte string.
  static List<String>? _decodeSegments(List<Object?> raw, List<String> blockedReasons) {
    final segs = <String>[];
    for (final item in raw) {
      if (item is! Uint8List) {
        blockedReasons.add('Segment de chemin non textuel dans info.files');
        return null;
      }
      segs.add(_decodeText(item, blockedReasons));
    }
    return segs;
  }

  /// Removes bidi/control characters so they can never spoof the UI.
  static String _displayText(String s) {
    final buf = StringBuffer();
    for (final rune in s.runes) {
      if (rune < 32 || rune == 127 || (rune >= 0x80 && rune <= 0x9F)) continue;
      if (bidiControlRunes.contains(rune)) continue;
      buf.writeCharCode(rune);
    }
    return buf.toString();
  }

  static String? _validateSegments(List<String> segments) {
    if (segments.isEmpty) return 'Chemin de fichier vide';
    for (final seg in segments) {
      if (seg.isEmpty || seg == '.' || seg == '..') {
        return 'Tentative de traversée de répertoire détectée ("$seg")';
      }
      // Win32 strips trailing dots/spaces: ".. " or "..." would become ".."
      final trimmed = seg.replaceFirst(RegExp(r'[\s.]+$'), '');
      if (trimmed.isEmpty) {
        return 'Nom de fichier ou dossier invalide ("$seg")';
      }
      if (seg.contains('/') || seg.contains(r'\')) {
        return 'Séparateur de chemin interdit dans "$seg"';
      }
      if (_winDrivePattern.hasMatch(seg)) {
        return 'Chemin absolu Windows interdit ("$seg")';
      }
      if (RegExp(r'[<>:"|?*]').hasMatch(seg)) {
        return 'Caractère interdit dans le nom de fichier ("$seg")';
      }
      final base = trimmed.split('.').first.split(':').first.trim().toUpperCase();
      if (windowsReservedNames.contains(base)) {
        return 'Nom de périphérique Windows réservé ("$seg")';
      }
      for (final rune in seg.runes) {
        if (rune < 32 || rune == 127 || (rune >= 0x80 && rune <= 0x9F)) {
          return 'Caractères de contrôle interdits dans le nom de fichier';
        }
        if (bidiControlRunes.contains(rune)) {
          return 'Caractère Unicode invisible/RTLO (usurpation d\'extension) détecté';
        }
      }
    }
    return null;
  }

  static String _extractExtension(String fileName) {
    // NTFS alternate data streams ("payload.exe:x", "payload.exe::$DATA")
    // must be judged on the real file name.
    final colon = fileName.indexOf(':');
    final real = colon >= 0 ? fileName.substring(0, colon) : fileName;
    final trimmed = real.replaceFirst(RegExp(r'[\s.]+$'), '');
    final dot = trimmed.lastIndexOf('.');
    if (dot < 0 || dot == trimmed.length - 1) return '';
    return trimmed.substring(dot).toLowerCase();
  }

  static bool _isValidTrackerUrl(Uint8List rawUrl) {
    try {
      final url = utf8.decode(rawUrl, allowMalformed: false);
      final uri = Uri.tryParse(url);
      if (uri == null) return false;
      return allowedTrackerSchemes.contains(uri.scheme.toLowerCase()) &&
          uri.host.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static (Uint8List, List<String>) _rebuildCleanTorrent(
    Map<String, Object?> root,
    Uint8List rawInfoBytes,
  ) {
    const kept = {'announce', 'announce-list', 'info'};
    final removed = root.keys.where((k) => !kept.contains(k)).toList()..sort();

    final encodedEntries = <(String, Uint8List)>[];

    final announce = root['announce'];
    if (announce is Uint8List && _isValidTrackerUrl(announce)) {
      encodedEntries.add(('announce', Bencode.encode(announce)));
    }

    final announceList = root['announce-list'];
    if (announceList is List) {
      final cleanTiers = <List<Uint8List>>[];
      for (final tier in announceList) {
        if (tier is List) {
          final valid = tier
              .whereType<Uint8List>()
              .where(_isValidTrackerUrl)
              .toList();
          if (valid.isNotEmpty) {
            cleanTiers.add(valid);
          }
        }
      }
      if (cleanTiers.isNotEmpty) {
        encodedEntries.add(('announce-list', Bencode.encode(cleanTiers)));
      }
    }

    // Inject raw `info` dictionary bytes verbatim to preserve bit-exact SHA-1 info_hash
    encodedEntries.add(('info', rawInfoBytes));
    encodedEntries.sort((a, b) => a.$1.compareTo(b.$1));

    final out = BytesBuilder(copy: false);
    out.addByte(0x64); // 'd'
    for (final (key, encodedVal) in encodedEntries) {
      final keyBytes = Uint8List.fromList(latin1.encode(key));
      out.add(ascii.encode('${keyBytes.length}:'));
      out.add(keyBytes);
      out.add(encodedVal);
    }
    out.addByte(0x65); // 'e'

    return (out.toBytes(), removed);
  }
}
