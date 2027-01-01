import 'package:flutter_test/flutter_test.dart';
import 'package:bnsh_tv/playlist.dart';
void main() {
  test('parses metadata and ignores invalid schemes', () {
    final list = parsePlaylist('#EXTM3U\n#EXTINF:-1 group-title="News",Channel A\nhttps://example.com/live.m3u8\n#EXTINF:-1,Invalid\nfile:///tmp/a');
    expect(list.length, 1);
    expect(list.first.name, 'Channel A');
    expect(list.first.group, 'News');
  });
  test('rejects embedded credentials and hostless URLs', () {
    final list = parsePlaylist('#EXTM3U\n#EXTINF:-1,Private\nhttps://user:secret@example.com/live\n#EXTINF:-1,Hostless\nhttps:///live\n#EXTINF:-1,Public\nhttps://example.com/live');
    expect(list.map((c) => c.name), ['Public']);
  });
  test('accepts only host-bearing HTTPS artwork without embedded credentials', () {
    final artwork = [
      'https://example.com/logo.png?size=48',
      'http://example.com/logo.png',
      'https://user:password@example.com/logo.png',
      'https:///logo.png',
      'file:///tmp/logo.png',
      'https://[not-an-ip]/logo.png',
      '',
    ];
    final input = [
      '#EXTM3U',
      for (var i = 0; i < artwork.length; i++) ...[
        '#EXTINF:-1 tvg-logo="${artwork[i]}",Channel $i',
        'https://example.com/live/$i.m3u8',
      ],
    ].join('\n');
    final channels = parsePlaylist(input);
    expect(channels, hasLength(artwork.length));
    expect(channels.first.logo, artwork.first);
    expect(channels.skip(1).map((c) => c.logo), everyElement(isEmpty));
    expect(channels.map((c) => c.url), [
      for (var i = 0; i < artwork.length; i++)
        'https://example.com/live/$i.m3u8',
    ]);
  });
}
