import 'dart:convert';

import 'package:bnsh_tv/main.dart';
import 'package:bnsh_tv/radio_directory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main(){
  testWidgets('Android switches between Radio and cached Live TV catalogue',(tester)async{
    SharedPreferences.setMockInitialValues({
      'source':'India',
      'playlist-India':'#EXTM3U\n#EXTINF:-1,Cached TV\nhttps://example.com/video.m3u8',
      'favorites':['https://example.com/video.m3u8'],
      'update.automatic':false,
    });
    final directory=RadioDirectory(client:MockClient((request)async{
      if(request.url.path=='/json/servers')return http.Response('[]',200);
      expect(request.url.queryParameters['countrycode'],'IN');
      return http.Response(jsonEncode([{
        'name':'Example Radio','url_resolved':'https://example.com/audio',
        'lastcheckok':1,'country':'India','codec':'MP3',
      }]),200);
    }));
    await tester.pumpWidget(MaterialApp(home:Television(radioDirectory:directory)));
    await tester.pumpAndSettle();
    expect(find.text('Cached TV'),findsOneWidget);
    await tester.tap(find.text('Radio'));
    await tester.pumpAndSettle();
    expect(find.text('Example Radio'),findsOneWidget);
    expect(find.text('Cached TV'),findsNothing);
    await tester.tap(find.text('Live TV'));
    await tester.pumpAndSettle();
    expect(find.text('Cached TV'),findsOneWidget);
    expect(find.text('Example Radio'),findsNothing);
    final prefs=await SharedPreferences.getInstance();
    expect(prefs.getStringList('favorites'),['https://example.com/video.m3u8']);
    await tester.pumpWidget(const SizedBox());
  },variant:TargetPlatformVariant.only(TargetPlatform.android));
}
