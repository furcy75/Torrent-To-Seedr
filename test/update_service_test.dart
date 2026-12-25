import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:safetorrent/app_version.dart';
import 'package:safetorrent/services/update_service.dart';

void main() {
  test('kAppVersion matches pubspec.yaml version', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)', multiLine: true)
        .firstMatch(pubspec);
    expect(match, isNotNull);
    expect(kAppVersion, equals(match!.group(1)));
  });

  test('UpdateService.compareVersions compares semantic versions accurately', () {
    expect(UpdateService.compareVersions('2.9.0', '2.8.0'), greaterThan(0));
    expect(UpdateService.compareVersions('v2.10.0', '2.9.0'), greaterThan(0));
    expect(UpdateService.compareVersions('2.9.0', '2.9.0+26'), equals(0));
    expect(UpdateService.compareVersions('2.8.9', '2.9.0'), lessThan(0));
    expect(UpdateService.compareVersions('3.0.0', '2.99.99'), greaterThan(0));
  });

  test('UpdateService.checkForUpdate parses valid GitHub release and rejects untrusted asset URLs',
      () async {
    final fakeRelease = {
      'tag_name': 'v9.9.9',
      'draft': false,
      'prerelease': false,
      'html_url': 'https://github.com/furcy75/Torrent-To-Seedr/releases/tag/v9.9.9',
      'body': 'New release notes',
      'assets': [
        {
          'name': UpdateService.preferredAssetName() ?? 'TorrentToSeedr-Windows-Portable.zip',
          'browser_download_url':
              'https://github.com/furcy75/Torrent-To-Seedr/releases/download/v9.9.9/TorrentToSeedr-Windows-Portable.zip',
          'size': 123456,
          'digest':
              'sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        },
      ],
    };

    final service = UpdateService(
      client: MockClient((_) async => http.Response(jsonEncode(fakeRelease), 200)),
    );
    final info = await service.checkForUpdate(currentVersion: '2.9.0');
    expect(info, isNotNull);
    expect(info!.latestVersion, equals('9.9.9'));
    expect(info.sha256, hasLength(64));

    // Up-to-date returns null
    final upToDate = await service.checkForUpdate(currentVersion: '9.9.9');
    expect(upToDate, isNull);

    // Draft release returns null
    final draftRelease = Map<String, Object?>.from(fakeRelease)..['draft'] = true;
    final draftService = UpdateService(
      client: MockClient((_) async => http.Response(jsonEncode(draftRelease), 200)),
    );
    expect(await draftService.checkForUpdate(currentVersion: '1.0.0'), isNull);
  });

  test('UpdateService rejects untrusted release/asset URLs and traversal tags', () {
    expect(
      UpdateService.isTrustedGitHubUrl(
        'https://github.com/furcy75/Torrent-To-Seedr/releases/download/v2.10.1/app.exe',
        isAsset: true,
      ),
      isTrue,
    );
    expect(
      UpdateService.isTrustedGitHubUrl(
        'https://github.com/furcy75/Torrent-To-Seedr/releases/download/../../evil/repo/app.exe',
        isAsset: true,
      ),
      isFalse,
    );
    expect(
      UpdateService.isTrustedGitHubUrl('file:///C:/Windows/System32/calc.exe', isAsset: false),
      isFalse,
    );
    expect(
      UpdateService.isTrustedGitHubUrl('http://github.com/furcy75/Torrent-To-Seedr/releases/latest', isAsset: false),
      isFalse,
    );
  });
}
