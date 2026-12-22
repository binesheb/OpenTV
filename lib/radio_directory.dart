import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'playlist.dart';

class RadioFilter {
  const RadioFilter({this.countryCode='',this.language=''});
  final String countryCode, language;
  static const presets = <String,RadioFilter>{
    'India':RadioFilter(countryCode:'IN'),
    'Malayalam':RadioFilter(language:'malayalam'),
    'Tamil':RadioFilter(language:'tamil'),
    'Hindi':RadioFilter(language:'hindi'),
    'English':RadioFilter(language:'english'),
    'United Kingdom':RadioFilter(countryCode:'GB'),
    'United States':RadioFilter(countryCode:'US'),
    'UAE':RadioFilter(countryCode:'AE'),
    'Worldwide':RadioFilter(),
  };
  Map<String,String> parameters(String name) => {
    'hidebroken':'true','is_https':'true','order':'clickcount',
    'reverse':'true','limit':'200',
    if(countryCode.isNotEmpty)'countrycode':countryCode,
    if(language.isNotEmpty)'language':language,
    if(name.trim().isNotEmpty)'name':name.trim(),
  };
}

List<Channel> parseRadioStations(Object? data) {
  if(data is! List)throw const FormatException('Expected station list');
  final result=<Channel>[];
  final seen=<String>{};
  String field(Map station,String key){
    final value=station[key];
    return value is String?value.trim():'';
  }
  for(final item in data.take(200)){
    if(item is! Map)continue;
    final name=field(item,'name');
    final resolved=field(item,'url_resolved');
    final url=resolved.isEmpty?field(item,'url'):resolved;
    final uri=Uri.tryParse(url);
    // Do not weaken Android cleartext policy for radio.
    if(name.isEmpty||name.length>256||url.length>4096||uri==null||
      uri.scheme!='https'||uri.host.isEmpty||uri.userInfo.isNotEmpty||
      item['lastcheckok']!=1||!seen.add(url))continue;
    final metadata=[field(item,'country'),field(item,'language'),field(item,'codec')]
      .where((v)=>v.isNotEmpty&&v.length<=120).join(' • ');
    result.add(Channel(name,url,metadata,'',hls:item['hls']==1));
  }
  return result;
}

class RadioDirectory {
  RadioDirectory({http.Client? client}):_client=client??http.Client();
  final http.Client _client;
  Future<List<String>>? _serverList;
  static const _primary='all.api.radio-browser.info';
  static const _fallbacks=['de1.api.radio-browser.info','fi1.api.radio-browser.info'];
  static final _mirror=RegExp(r'^[a-z0-9-]+\.api\.radio-browser\.info$');

  Future<Object?> _get(Uri uri) async {
    // No redirects to arbitrary destinations; bound both latency and response bytes.
    final request=http.Request('GET',uri)
      ..followRedirects=false
      ..headers['User-Agent']='OpenTV/0.2.3 (github.com/binesheb/OpenTV)'
      ..headers['Accept']='application/json';
    final response=await _client.send(request).timeout(const Duration(seconds:8));
    if(response.statusCode!=200){
      // Cancel rather than buffering an unsuccessful response.
      await response.stream.listen((_){}).cancel();
      throw const FormatException('Directory unavailable');
    }
    final bytes=<int>[];
    final iterator=StreamIterator(response.stream);
    try{
      await (() async {
        while(await iterator.moveNext()){
          final chunk=iterator.current;
          if(bytes.length+chunk.length>2*1024*1024){
            throw const FormatException('Directory response too large');
          }
          bytes.addAll(chunk);
        }
      })().timeout(const Duration(seconds:8));
    }finally{
      await iterator.cancel();
    }
    return jsonDecode(utf8.decode(bytes));
  }
  Future<List<String>> _discover() async {
    try{
      final data=await _get(Uri.https(_primary,'/json/servers'));
      if(data is List){
        final names=data.whereType<Map>().map((s)=>s['name'])
          .whereType<String>().map((s)=>s.toLowerCase())
          .where(_mirror.hasMatch).where((s)=>s!=_primary).toSet().toList();
        names.shuffle(Random());
        if(names.isNotEmpty)return [...names.take(2),_primary];
      }
    }catch(_){/* use documented fallback hosts */}
    return [_primary,..._fallbacks];
  }

  Future<List<Channel>> search(RadioFilter filter,{String name=''}) async {
    final servers=await (_serverList??=_discover());
    for(final host in servers){
      try{
        final data=await _get(Uri.https(host,'/json/stations/search',filter.parameters(name)));
        return parseRadioStations(data);
      }catch(_){/* try another trusted mirror */}
    }
    _serverList=null;
    throw const FormatException('Radio directory unavailable');
  }

  void close()=>_client.close();
}
