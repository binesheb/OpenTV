import 'dart:convert';
import 'package:bnsh_tv/radio_directory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String,Object> station(String url,{String name='Test Radio',int checked=1,int hls=0}) => {
  'name':name,'url_resolved':url,'lastcheckok':checked,'hls':hls,
  'country':'India','language':'malayalam','codec':'MP3',
};

void main(){
  test('radio parser rejects broken, insecure, malformed and duplicate stations',(){
    final stations=parseRadioStations([
      station('https://example.com/stream',hls:1),
      station('https://example.com/stream'),
      station('http://example.com/stream'),
      station('https://secret@example.com/stream'),
      station('https://example.com/broken',checked:0),
      station('file:///etc/passwd'),
      station('https://example.com/empty',name:' '),
      42,
    ]);
    expect(stations,hasLength(1));
    expect(stations.single.hls,isTrue);
    expect(stations.single.group,contains('malayalam'));
    expect(()=>parseRadioStations({}),throwsFormatException);
  });
  test('radio filters use country code, exact encoded search and bounded result',(){
    final p=RadioFilter.presets['India']!.parameters('  FM & News ');
    expect(p['countrycode'],'IN');
    expect(p['name'],'FM & News');
    expect(p['is_https'],'true');
    expect(p['hidebroken'],'true');
    expect(p['limit'],'200');
    expect(RadioFilter.presets['Malayalam']!.parameters('')['language'],'malayalam');
  });
  test('mirror discovery restricts hosts and retries failed directories',()async{
    final requests=<Uri>[];
    final directory=RadioDirectory(client:MockClient((request)async{
      requests.add(request.url);
      expect(request.url.scheme,'https');
      expect(request.headers['User-Agent'],contains('OpenTV'));
      if(request.url.path=='/json/servers')return http.Response(jsonEncode([
        {'name':'evil.example'},{'name':'de1.api.radio-browser.info'}
      ]),200);
      if(request.url.host=='de1.api.radio-browser.info')return http.Response('down',503);
      expect(request.url.host,'all.api.radio-browser.info');
      expect(request.url.path,'/json/stations/search');
      expect(request.url.queryParameters['name'],'Radio & FM');
      return http.Response(jsonEncode([station('https://example.com/live')]),200);
    }));
    addTearDown(directory.close);
    expect(await directory.search(RadioFilter.presets['India']!,name:'Radio & FM'),hasLength(1));
    expect(requests.map((u)=>u.host),['all.api.radio-browser.info','de1.api.radio-browser.info','all.api.radio-browser.info']);
  });
  test('empty results are valid, not a service error',()async{
    final directory=RadioDirectory(client:MockClient((request)async=>http.Response('[]',200)));
    addTearDown(directory.close);
    expect(await directory.search(const RadioFilter()),isEmpty);
  });
}
