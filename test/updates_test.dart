import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:bnsh_tv/updates.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> release(String tag, {bool preview = false, bool draft = false}) => {
  'tag_name': tag, 'prerelease': preview, 'draft': draft,
  'published_at': '2026-12-21T00:00:00Z', 'body': 'Changes',
  'assets': <Map<String, Object?>>[<String, Object?>{
    'name': 'OpenTV-Android-$tag.apk', 'state': 'uploaded', 'size': 52428800,
    'digest': 'sha256:${List.filled(64, 'a').join()}',
    'browser_download_url': 'https://github.com/binesheb/OpenTV/releases/download/$tag/OpenTV-Android-$tag.apk',
  }],
};

void main() {
  test('numeric version ordering and highest eligible release', () {
    expect(selectRelease([release('v0.9.0'), release('v0.10.0')], '0.2.0', previews: true)?.tag, 'v0.10.0');
    expect(selectRelease([release('v0.2.0'), release('v0.1.0')], '0.2.0', previews: true), isNull);
  });
  test('draft and preview policy', () {
    final releases = [release('v0.3.0'), release('v0.4.0', preview: true), release('v0.5.0', draft: true)];
    expect(selectRelease(releases, '0.2.0', previews: false)?.tag, 'v0.3.0');
    expect(selectRelease(releases, '0.2.0', previews: true)?.tag, 'v0.4.0');
  });
  test('invalid and unrelated assets fail closed', () {
    for (final override in <Map<String, Object?>>[
      {'digest': null}, {'digest': 'sha256:123'}, {'size': 0}, {'size': maxApkBytes + 1},
      {'browser_download_url': 'https://example.com/OpenTV-Android-v1.0.0.apk'},
      {'name': 'unknown.apk'}, {'state': 'new'},
    ]) {
      final item = release('v1.0.0');
      final assets = item['assets'] as List<Map<String, Object?>>;
      assets.single.addAll(override);
      expect(selectRelease([item], '0.2.0', previews: true), isNull);
    }
  });
  test('malformed tags, ambiguous assets and invalid response', () {
    expect(selectRelease([release('v1.2.3-beta'), release('v01.2.3')], '0.2.0', previews: true), isNull);
    final item = release('v1.0.0');
    final assets = item['assets'] as List<Map<String, Object?>>;
    assets.add(assets.single);
    expect(selectRelease([item], '0.2.0', previews: true), isNull);
    expect(() => selectRelease({}, '0.2.0', previews: true), throwsFormatException);
  });

  test('published v0.2.0 contract and future release lookup via GitHub API', () async {
    final published = release('v0.2.0');
    final asset = (published['assets'] as List<Map<String, Object?>>).single;
    asset['digest'] = 'sha256:c17b3f0d68af201285e299827aa5ee58da1bfaaccbd8b8f57591a292e49f14d5';
    asset['size'] = 52381274;
    final next = release('v0.2.1');
    final transport = MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.url.toString(), 'https://api.github.com/repos/binesheb/OpenTV/releases?per_page=30');
      expect(request.headers['accept'], 'application/vnd.github+json');
      expect(request.headers['user-agent'], 'OpenTV-Android-Updater');
      expect(request.followRedirects, isFalse);
      return http.Response(jsonEncode([published, next]), 200);
    });
    addTearDown(transport.close);
    expect((await fetchUpdate('0.1.0', false, client: transport))?.tag, 'v0.2.1');
    expect((await fetchUpdate('0.2.0', false, client: transport))?.tag, 'v0.2.1');
    expect(await fetchUpdate('0.2.1', false, client: transport), isNull);
    final parsed = selectRelease([published], '0.1.0', previews: true);
    expect(parsed?.digest, 'c17b3f0d68af201285e299827aa5ee58da1bfaaccbd8b8f57591a292e49f14d5');
    expect(parsed?.size, 52381274);
  });
  test('network errors, redirects, malformed and oversized release metadata fail closed', () async {
    for (final entry in <http.Response>[
      http.Response('rate limited', 403),
      http.Response('redirect', 302),
      http.Response('{invalid json', 200),
      http.Response('{"message":"unexpected"}', 200),
      http.Response(List.filled(2 * 1024 * 1024 + 1, 'x').join(), 200),
    ]) {
      final transport = MockClient((_) async => entry);
      try {
        await expectLater(fetchUpdate('0.2.0', true, client: transport), throwsFormatException);
      } finally {
        transport.close();
      }
    }
  });
}
