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
}
