import 'dart:async';
import 'package:bnsh_tv/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

http.Response catalogue(String label) => http.Response(
  '#EXTM3U\n#EXTINF:-1,$label\nhttps://example.com/video.m3u8', 200);

void main() {
  testWidgets('superseded refresh cannot overwrite the newer offline catalogue',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'source': 'India',
      'update.automatic': false,
    });
    final older = Completer<http.Response>();
    final newer = Completer<http.Response>();
    var requests = 0;
    await tester.pumpWidget(MaterialApp(home: Television(
      fetchPlaylist: (_) async {
        switch (++requests) {
          case 1: return catalogue('Initial TV');
          case 2: return older.future;
          case 3: return newer.future;
          default: return http.Response('unavailable', 503);
        }
      },
    )));
    await tester.pumpAndSettle();
    expect(find.text('Initial TV'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pump();
    expect(requests, 3);

    newer.complete(catalogue('New TV'));
    await tester.pumpAndSettle();
    expect(find.text('New TV'), findsOneWidget);
    older.complete(catalogue('Old TV'));
    await tester.pumpAndSettle();
    expect(find.text('New TV'), findsOneWidget);
    expect(find.text('Old TV'), findsNothing);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('playlist-India'), contains('New TV'));
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();
    expect(requests, 4);
    expect(find.text('New TV'), findsOneWidget);
    expect(find.text('Old TV'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
