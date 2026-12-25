import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:safetorrent/models/safety_report.dart';
import 'package:safetorrent/models/torrent_result.dart';
import 'package:safetorrent/sandbox/bencode.dart';
import 'package:safetorrent/sandbox/torrent_sanitizer.dart';

/// Isolated Dart Isolate Sandbox Worker.
///
/// Runs 100% on-device (Android APK, Windows EXE, Linux binary) with zero PC/server:
/// 1. Executes inside a separate memory-isolated Dart Isolate (`Isolate.run`).
/// 2. Pure raw HTTP streaming (ZERO WebView, ZERO browser, ZERO JavaScript).
/// 3. Hard 2 MiB ceiling in RAM + rejects `text/html` pages immediately.
/// 4. Strict SSRF validation on initial URL AND every redirect hop (max 5 hops).
/// 5. Runs `TorrentSanitizer.inspectAndSanitize` and returns only the clean report
///    + rebuilt `.torrent` bytes.
class SandboxWorker {
  static const int maxRedirects = 5;
  static const Duration connectTimeout = Duration(seconds: 10);
  static const Duration totalTimeout = Duration(seconds: 18);
  static const String userAgent = 'TorrentToSeedr/2.0 (Standalone-Sandbox)';

  static Future<SandboxExecutionResult> fetchAndSanitize({
    String? torrentUrl,
    String? infoHash,
    bool strictVideoOnly = true,
    bool blockArchives = true,
    Set<String> allowedLocalHosts = const {},
  }) {
    final localList = allowedLocalHosts.map((h) => h.toLowerCase()).toList();
    final platformLabel = Platform.isAndroid
        ? 'Android OS Sandbox + Dart Isolate'
        : Platform.isWindows
            ? 'Windows + Dart Isolate'
            : 'Linux + Dart Isolate';

    return Isolate.run(
      () => _executeInIsolate(
        torrentUrl: torrentUrl,
        infoHash: infoHash,
        strictVideoOnly: strictVideoOnly,
        blockArchives: blockArchives,
        allowedLocalHosts: localList.toSet(),
        sandboxMode: platformLabel,
      ),
    );
  }

  /// Inspects and sanitizes a local `.torrent` file (from PC/mobile storage)
  /// inside an isolated Dart Isolate, enforcing the same 2 MiB ceiling and
  /// anti-malware rules as remote `.torrent` downloads.
  static Future<SandboxExecutionResult> inspectLocalBytes(
    Uint8List rawBytes, {
    bool strictVideoOnly = true,
    bool blockArchives = true,
  }) {
    final platformLabel = Platform.isAndroid
        ? 'Android OS Sandbox + Dart Isolate (Local)'
        : Platform.isWindows
            ? 'Windows + Dart Isolate (Local)'
            : 'Linux + Dart Isolate (Local)';

    if (rawBytes.length > Bencode.maxPayloadBytes) {
      return Future.value(
        SandboxExecutionResult(
          report: SafetyReport(
            status: SafetyStatus.blocked,
            safeToDownload: false,
            blockedReasons: const [
              'Fichier trop volumineux (> 2 Mo) pour un .torrent — bloqué.',
            ],
            sandboxMode: platformLabel,
          ),
        ),
      );
    }

    return Isolate.run(
      () => TorrentSanitizer.inspectAndSanitize(
        rawBytes,
        strictVideoOnly: strictVideoOnly,
        blockArchives: blockArchives,
        sandboxMode: platformLabel,
      ),
    );
  }

  /// Validate a URL against SSRF (scheme + private/loopback/link-local IP blocking).
  static Future<(bool, String)> isUrlSafeToFetch(
    String rawUrl, {
    Set<String> allowedLocalHosts = const {},
  }) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return (false, 'URL invalide ou malformée');
    }
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      return (false, 'Protocole interdit ("$scheme") — uniquement HTTP/HTTPS');
    }

    final host = uri.host.toLowerCase();
    if (allowedLocalHosts.contains(host)) {
      return (true, '');
    }

    if (host == 'localhost' ||
        host == 'localhost.localdomain' ||
        host.endsWith('.local')) {
      return (false, 'Accès hôte local refusé par le bac à sable ($host)');
    }

    final directIp = InternetAddress.tryParse(host);
    if (directIp != null) {
      if (isRestrictedIp(directIp)) {
        return (false, 'Adresse IP privée/interne bloquée par le bac à sable ($host)');
      }
      return (true, '');
    }

    try {
      final addresses = await InternetAddress.lookup(host).timeout(connectTimeout);
      if (addresses.isEmpty) {
        return (false, 'Domaine introuvable ($host)');
      }
      for (final addr in addresses) {
        if (isRestrictedIp(addr)) {
          return (
            false,
            'Adresse IP privée/interne bloquée par le bac à sable (${addr.address})',
          );
        }
      }
      return (true, '');
    } catch (_) {
      return (false, 'Impossible de résoudre le domaine ($host)');
    }
  }

  static bool isRestrictedIp(InternetAddress addr) {
    if (addr.isLoopback || addr.isLinkLocal || addr.isMulticast) return true;
    final bytes = addr.rawAddress;

    if (addr.type == InternetAddressType.IPv4 && bytes.length == 4) {
      final a = bytes[0];
      final b = bytes[1];
      if (a == 0) return true; // 0.0.0.0/8
      if (a == 10) return true; // 10.0.0.0/8
      if (a == 127) return true; // 127.0.0.0/8
      if (a == 169 && b == 254) return true; // 169.254.0.0/16 (cloud metadata / link-local)
      if (a == 172 && b >= 16 && b <= 31) return true; // 172.16.0.0/12
      if (a == 192 && b == 168) return true; // 192.168.0.0/16
      if (a == 100 && b >= 64 && b <= 127) return true; // 100.64.0.0/10 CGNAT
      if (a == 192 && b == 0 && bytes[2] == 0) return true; // 192.0.0.0/24 IETF protocol
      if (a == 198 && (b == 18 || b == 19)) return true; // 198.18.0.0/15 benchmarking
      if (a >= 224) return true; // Multicast & reserved
      return false;
    }

    if (addr.type == InternetAddressType.IPv6 && bytes.length == 16) {
      // Unspecified ::
      if (bytes.every((b) => b == 0)) return true;
      // Unique local fc00::/7
      if ((bytes[0] & 0xFE) == 0xFC) return true;
      // Link-local fe80::/10
      if (bytes[0] == 0xFE && (bytes[1] & 0xC0) == 0x80) return true;
      // Deprecated site-local fec0::/10
      if (bytes[0] == 0xFE && (bytes[1] & 0xC0) == 0xC0) return true;
      // Teredo 2001::/32
      if (bytes[0] == 0x20 && bytes[1] == 0x01 && bytes[2] == 0x00 && bytes[3] == 0x00) {
        return true;
      }
      // 6to4 2002::/16 and NAT64 64:ff9b::/96 can tunnel to private IPv4
      if (bytes[0] == 0x20 && bytes[1] == 0x02) return true;
      if (bytes[0] == 0x00 &&
          bytes[1] == 0x64 &&
          bytes[2] == 0xFF &&
          bytes[3] == 0x9B) {
        return true;
      }
      // IPv4-compatible ::/96 (deprecated) and IPv4-mapped ::ffff:0:0/96
      final first10Zero = bytes.sublist(0, 10).every((b) => b == 0);
      final isV4Compat = first10Zero && bytes[10] == 0 && bytes[11] == 0;
      final isV4Mapped = first10Zero && bytes[10] == 0xFF && bytes[11] == 0xFF;
      if (isV4Compat || isV4Mapped) {
        final v4 = InternetAddress.fromRawAddress(
          Uint8List.fromList(bytes.sublist(12, 16)),
          type: InternetAddressType.IPv4,
        );
        return isRestrictedIp(v4);
      }
    }

    return false;
  }

  static Future<SandboxExecutionResult> _executeInIsolate({
    required String? torrentUrl,
    required String? infoHash,
    required bool strictVideoOnly,
    required bool blockArchives,
    required Set<String> allowedLocalHosts,
    required String sandboxMode,
  }) async {
    final candidates = <String>[];
    if (torrentUrl != null && torrentUrl.trim().isNotEmpty) {
      candidates.add(torrentUrl.trim());
    }
    final cleanHash = (infoHash ?? '').trim().toUpperCase();
    if (RegExp(r'^[0-9A-F]{40}$').hasMatch(cleanHash)) {
      candidates.add('https://itorrents.org/torrent/$cleanHash.torrent');
      candidates.add('https://torcache.net/torrent/$cleanHash.torrent');
    }

    if (candidates.isEmpty) {
      return SandboxExecutionResult(
        report: SafetyReport(
          status: SafetyStatus.blocked,
          safeToDownload: false,
          blockedReasons: ['Aucune URL .torrent ni info_hash valide fourni.'],
          sandboxMode: sandboxMode,
        ),
      );
    }

    Uint8List? downloaded;
    String? lastError;

    for (final url in candidates) {
      final (bytes, err) = await _downloadSafe(url, allowedLocalHosts);
      if (bytes != null) {
        downloaded = bytes;
        break;
      }
      lastError = err;
    }

    if (downloaded == null) {
      return SandboxExecutionResult(
        report: SafetyReport(
          status: SafetyStatus.unverified,
          safeToDownload: false,
          blockedReasons: [
            lastError ?? 'Impossible de récupérer le fichier .torrent dans le bac à sable.',
          ],
          sandboxMode: sandboxMode,
        ),
      );
    }

    final result = TorrentSanitizer.inspectAndSanitize(
      downloaded,
      strictVideoOnly: strictVideoOnly,
      blockArchives: blockArchives,
      sandboxMode: sandboxMode,
    );

    // Prevent bait-and-switch: if caller knew the expected SHA-1 info_hash,
    // reject any .torrent whose real info_hash differs.
    if (cleanHash.length == 40 &&
        result.report.infoHash != null &&
        result.report.infoHash!.toUpperCase() != cleanHash) {
      return SandboxExecutionResult(
        report: SafetyReport(
          status: SafetyStatus.blocked,
          safeToDownload: false,
          infoHash: result.report.infoHash,
          torrentName: result.report.torrentName,
          totalSizeBytes: result.report.totalSizeBytes,
          fileCount: result.report.fileCount,
          videoFileCount: result.report.videoFileCount,
          files: result.report.files,
          blockedReasons: [
            'Empreinte SHA-1 (info_hash) différente du torrent demandé — blocage anti-substitution.',
            ...result.report.blockedReasons,
          ],
          warnings: result.report.warnings,
          sandboxMode: sandboxMode,
        ),
      );
    }

    return result;
  }

  static Future<(Uint8List?, String?)> _downloadSafe(
    String startUrl,
    Set<String> allowedLocalHosts,
  ) async {
    final client = HttpClient()..connectionTimeout = connectTimeout;
    var currentUrl = startUrl;
    final stopwatch = Stopwatch()..start();

    Duration remainingTimeout() {
      final rem = totalTimeout - stopwatch.elapsed;
      if (rem <= Duration.zero) {
        throw TimeoutException('Total sandbox download timeout exceeded');
      }
      return rem;
    }

    try {
      for (var hop = 0; hop <= maxRedirects; hop++) {
        final (ok, reason) = await isUrlSafeToFetch(
          currentUrl,
          allowedLocalHosts: allowedLocalHosts,
        );
        if (!ok) return (null, reason);

        final uri = Uri.parse(currentUrl);
        final hostLower = uri.host.toLowerCase();
        final request = await client.getUrl(uri).timeout(remainingTimeout());
        request.followRedirects = false;
        request.headers.set(HttpHeaders.userAgentHeader, userAgent);
        request.headers.set(
          HttpHeaders.acceptHeader,
          'application/x-bittorrent, application/octet-stream;q=0.9, */*;q=0.1',
        );

        final response = await request.close().timeout(remainingTimeout());

        // Defend against DNS rebinding TOCTOU by verifying the actual connected peer IP.
        final remoteAddr = response.connectionInfo?.remoteAddress;
        if (remoteAddr != null &&
            !allowedLocalHosts.contains(hostLower) &&
            isRestrictedIp(remoteAddr)) {
          await response.drain<void>().timeout(remainingTimeout()).catchError((_) {});
          return (null, 'Rebond DNS bloqué vers une adresse IP privée ou locale.');
        }

        if (response.statusCode >= 300 &&
            response.statusCode < 400 &&
            response.headers.value(HttpHeaders.locationHeader) != null) {
          final loc = response.headers.value(HttpHeaders.locationHeader)!;
          final nextUri = uri.resolve(loc);
          await response.drain<void>().timeout(remainingTimeout()).catchError((_) {});
          if (uri.scheme == 'https' && nextUri.scheme != 'https') {
            return (null, 'Rétrogradation HTTPS → HTTP bloquée lors de la redirection.');
          }
          currentUrl = nextUri.toString();
          continue;
        }

        if (response.statusCode != 200) {
          await response.drain<void>().timeout(remainingTimeout()).catchError((_) {});
          return (null, 'Serveur distant a répondu HTTP ${response.statusCode}');
        }

        if (response.contentLength > Bencode.maxPayloadBytes) {
          await response.drain<void>().timeout(remainingTimeout()).catchError((_) {});
          return (null, 'Fichier trop volumineux (> 2 Mo) pour un .torrent — bloqué.');
        }

        final contentType = (response.headers.contentType?.mimeType ?? '').toLowerCase();
        if (contentType.contains('text/html') || contentType.contains('xhtml')) {
          await response.drain<void>().timeout(remainingTimeout()).catchError((_) {});
          return (
            null,
            'Le serveur a renvoyé une page HTML au lieu d\'un fichier .torrent (bloqué).',
          );
        }

        final builder = BytesBuilder(copy: false);
        var total = 0;
        await for (final chunk in response.timeout(remainingTimeout())) {
          if (stopwatch.elapsed > totalTimeout) {
            throw TimeoutException('Total sandbox download timeout exceeded');
          }
          total += chunk.length;
          if (total > Bencode.maxPayloadBytes) {
            return (null, 'Fichier trop volumineux (> 2 Mo) pour un .torrent — bloqué.');
          }
          builder.add(chunk);
        }
        return (builder.toBytes(), null);
      }
      return (null, 'Trop de redirections HTTP');
    } on TimeoutException {
      return (null, 'Délai d\'attente dépassé lors de la récupération du .torrent');
    } catch (e) {
      return (null, 'Erreur réseau : $e');
    } finally {
      client.close(force: true);
    }
  }
}
