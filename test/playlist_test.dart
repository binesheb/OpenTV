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
}
