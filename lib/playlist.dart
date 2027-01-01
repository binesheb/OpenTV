class Channel {
  final String name, url, group, logo;
  final bool hls;
  const Channel(this.name, this.url, this.group, this.logo, {this.hls = false});
}
List<Channel> parsePlaylist(String source) {
  final result = <Channel>[];
  String? name;
  String group = '', logo = '';
  for (final raw in source.split('\n')) {
    final line = raw.trim();
    if (line.startsWith('#EXTINF:')) {
      final comma = line.indexOf(RegExp(r',(?=(?:[^"]*"[^"]*")*[^"]*$)'));
      name = comma < 0 ? null : line.substring(comma + 1).trim();
      group = RegExp(r'group-title="([^"]*)"').firstMatch(line)?.group(1) ?? '';
      final artwork = RegExp(r'tvg-logo="([^"]*)"').firstMatch(line)?.group(1) ?? '';
      final artworkUri = Uri.tryParse(artwork);
      // The UI loads remote artwork only over HTTPS. Reject malformed,
      // hostless and credential-bearing URLs before they reach Image.network.
      logo = artworkUri != null && artworkUri.scheme == 'https' &&
          artworkUri.host.isNotEmpty && artworkUri.userInfo.isEmpty
          ? artwork : '';
    } else if (line.isNotEmpty && !line.startsWith('#')) {
      final uri = Uri.tryParse(line);
      if (name != null && name.isNotEmpty && uri != null && uri.host.isNotEmpty && uri.userInfo.isEmpty && ['http','https'].contains(uri.scheme)) {
        result.add(Channel(name, line, group, logo));
      }
      name = null;
    }
  }
  return result;
}
