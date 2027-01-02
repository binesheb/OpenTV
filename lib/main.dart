import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
import 'playlist.dart';
import 'updates.dart';
import 'screen_awake.dart';
import 'radio_directory.dart';
void main() => runApp(const MaterialApp(debugShowCheckedModeBanner:false, home: Television()));
class Television extends StatefulWidget {
  const Television({super.key, this.radioDirectory, this.fetchPlaylist});
  final RadioDirectory? radioDirectory;
  final Future<http.Response> Function(Uri)? fetchPlaylist;
  @override State<Television> createState()=>_TelevisionState();
}
class _TelevisionState extends State<Television> with WidgetsBindingObserver {
  final sources={'India':'countries/in','Malayalam':'languages/mal','Tamil':'languages/tam','Hindi':'languages/hin','English':'languages/eng','Worldwide':'index'};
  String source='India', query='', error='', category='';
  bool muted=false, radio=false;
  String radioSource='India';
  late final radioDirectory=widget.radioDirectory??RadioDirectory();
  Timer? radioSearchTimer;
  List<Channel> channels=[];
  Set<String> favorites={};
  bool loading=true, tuning=false, full=false, onlyFavorites=false;
  Channel? current;
  VideoPlayerController? player;
  int loadId=0,tuneId=0;
  final screenAwake = PlaybackScreenAwake(
    supported: !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
  );
  bool foreground = false;
  @override void initState(){
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    restore();
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    foreground = state == AppLifecycleState.resumed;
    syncScreenAwake();
  }
  void syncScreenAwake(){
    final value = player?.value;
    screenAwake.update(
      foreground: foreground,
      playing: value?.isPlaying == true,
      audioOnly: radio,
      failed: value?.hasError == true,
    );
  }
  Future<void> restore() async {
    final p=await SharedPreferences.getInstance();
    if(!mounted)return;
    favorites=(p.getStringList('favorites')??[]).toSet();
    final saved=p.getString('source');
    if(sources.containsKey(saved))source=saved!;
    if(!radio)await load(resume:p.getString('last'));
  }
  Future<void> load({String? resume}) async {
    if(radio){await loadRadio();return;}
    final id=++loadId, selected=source;
    setState((){loading=true;error='';});
    try{
      final p=await SharedPreferences.getInstance();
      final key='playlist-$selected';
      String? data;
      try{
        final response=await (widget.fetchPlaylist??http.get)(Uri.parse('https://iptv-org.github.io/iptv/${sources[selected]}.m3u')).timeout(const Duration(seconds:20));
        if(response.statusCode!=200||parsePlaylist(response.body).isEmpty)throw Exception('Playlist unavailable');
        // A superseded refresh must not replace the last good offline catalogue.
        if(!mounted||id!=loadId)return;
        data=response.body;
        await p.setString(key,data);
      }catch(_){data=p.getString(key);}
      if(data==null)throw Exception('No cache');
      final list=parsePlaylist(data);
      if(!mounted||id!=loadId)return;
      setState((){channels=list;category='';loading=false;});
      await p.setString('source',selected);
      if(resume!=null&&mounted&&id==loadId){for(final c in list){if(c.url==resume){await tune(c);break;}}}
    }catch(_){if(mounted&&id==loadId)setState((){loading=false;error='Unable to load channels. Retry using refresh.';});}
  }
  Future<void> loadRadio() async {
    radioSearchTimer?.cancel();
    final id=++loadId;
    setState((){loading=true;error='';});
    try{
      final list=await radioDirectory.search(RadioFilter.presets[radioSource]!,name:query);
      if(!mounted||id!=loadId||!radio)return;
      setState((){channels=list;loading=false;});
    }catch(_){
      if(mounted&&id==loadId&&radio)setState((){channels=[];loading=false;error='Unable to load radio stations. Try refresh.';});
    }
  }
  void searchRadio(String name){
    radioSearchTimer?.cancel();
    ++loadId;
    setState((){query=name;loading=true;channels=[];});
    radioSearchTimer=Timer(const Duration(milliseconds:450),(){if(mounted&&radio)loadRadio();});
  }
  Future<void> switchMode(bool nextRadio) async {
    if(radio==nextRadio)return;
    radioSearchTimer?.cancel();
    final id=++loadId;
    ++tuneId;
    final old=player;
    setState((){
      radio=nextRadio;player=null;current=null;channels=[];
      tuning=false;loading=true;error='';query='';category='';onlyFavorites=false;
    });
    syncScreenAwake();
    await old?.dispose();
    if(mounted&&id==loadId)await load();
  }
  Future<void> tune(Channel c) async {
    final id=++tuneId;
    final isRadio=radio;
    final old=player;
    setState((){current=c;player=null;tuning=true;error='';});
    syncScreenAwake();
    await old?.dispose();
    if(!mounted||id!=tuneId)return;
    final next=VideoPlayerController.networkUrl(Uri.parse(c.url),
      formatHint:isRadio&&c.hls?VideoFormat.hls:null);
    try{
      await next.initialize().timeout(const Duration(seconds:20));
      if(!mounted||id!=tuneId){await next.dispose();return;}
      await next.setVolume(muted?0:1);
      if(!mounted||id!=tuneId){await next.dispose();return;}
      await next.play();
      if(!mounted||id!=tuneId){await next.dispose();return;}
      next.addListener((){
        if(!mounted || player != next)return;
        syncScreenAwake();
        if(next.value.hasError && error.isEmpty)setState(()=>error=isRadio?'Radio stream interrupted. Try another station.':'Stream interrupted. Try another channel.');
      });
      setState((){player=next;tuning=false;});
      syncScreenAwake();
      try { if(!isRadio){final p=await SharedPreferences.getInstance();
      if(id==tuneId)await p.setString('last',c.url);} } catch (_) { /* Playback remains available. */ }
    }catch(_){await next.dispose();if(mounted&&id==tuneId)setState((){player=null;tuning=false;error=isRadio?'Station unavailable. Try another station.':'Channel unavailable. Try another stream.';});}
  }
  Future<void> toggleFull() async {
    setState(()=>full=!full);
    await SystemChrome.setEnabledSystemUIMode(full?SystemUiMode.immersiveSticky:SystemUiMode.edgeToEdge);
    await SystemChrome.setPreferredOrientations(full?[DeviceOrientation.landscapeLeft,DeviceOrientation.landscapeRight]:[]);
  }
  void step(int delta){if(channels.isEmpty)return;final i=channels.indexOf(current??channels.first);tune(channels[(i+delta)%channels.length]);}
  Future<void> favorite(Channel c) async {setState((){if(!favorites.add(c.url))favorites.remove(c.url);});final p=await SharedPreferences.getInstance();await p.setStringList('favorites',favorites.toList());}
  @override void dispose(){radioSearchTimer?.cancel();radioDirectory.close();WidgetsBinding.instance.removeObserver(this);foreground=false;syncScreenAwake();loadId++;tuneId++;player?.dispose();SystemChrome.setPreferredOrientations([]);SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);super.dispose();}
  @override Widget build(BuildContext context){
    final categories=channels.map((c)=>c.group).where((g)=>g.isNotEmpty).toSet().toList()..sort();
    final visible=channels.where((c)=>(category.isEmpty||c.group==category)&&(!onlyFavorites||favorites.contains(c.url))&&(radio||'${c.name} ${c.group}'.toLowerCase().contains(query.toLowerCase()))).toList();
    return Theme(data:ThemeData.dark(useMaterial3:true),child:Scaffold(backgroundColor:const Color(0xff101116),
      appBar:full?null:AppBar(title:const Text('OpenTV'),actions:[
        if(!radio)IconButton(onPressed:()=>setState(()=>onlyFavorites=!onlyFavorites),icon:Icon(onlyFavorites?Icons.star:Icons.star_border)),
        IconButton(onPressed:()=>load(),icon:const Icon(Icons.refresh))]),
      body:SafeArea(child:Column(children:[
        if(!full && !kIsWeb && defaultTargetPlatform==TargetPlatform.android)
          Padding(padding:const EdgeInsets.fromLTRB(12,4,12,8),child:SegmentedButton<bool>(
            segments:const [ButtonSegment(value:false,label:Text('Live TV'),icon:Icon(Icons.tv)),ButtonSegment(value:true,label:Text('Radio'),icon:Icon(Icons.radio))],
            selected:{radio},onSelectionChanged:(value)=>switchMode(value.first))),
        Flexible(flex:full?3:1,fit:FlexFit.loose,child:AspectRatio(aspectRatio:16/9,child:ColoredBox(color:Colors.black,child:Stack(alignment:Alignment.center,children:[
          if(tuning)const CircularProgressIndicator()
          else if(radio)const Center(child:Icon(Icons.radio,size:48))
          else if(player!=null)Center(child:AspectRatio(aspectRatio:player!.value.aspectRatio,child:VideoPlayer(player!)))
          else const Text('Select a channel'),
          if(supportsUpdates) const Positioned(top:0,right:0,child:UpdateAction()),
          Positioned(bottom:0,left:0,right:0,child:Container(color:Colors.black54,child:Row(children:[
            IconButton(onPressed:()=>step(-1),icon:const Icon(Icons.skip_previous)),
            IconButton(onPressed:()async{final p=player;if(p!=null){if(p.value.isPlaying){await p.pause();}else{await p.play();}if(mounted)setState((){});}},icon:Icon(player?.value.isPlaying==true?Icons.pause:Icons.play_arrow)),
            Expanded(child:Text(current?.name??(radio?'Radio':'Live TV'),overflow:TextOverflow.ellipsis)),
            IconButton(tooltip: muted ? 'Unmute' : 'Mute', onPressed:() async {setState(()=>muted=!muted);await player?.setVolume(muted?0:1);},icon:Icon(muted?Icons.volume_off:Icons.volume_up)),
            IconButton(onPressed:()=>step(1),icon:const Icon(Icons.skip_next)),
            if(!radio)IconButton(onPressed:toggleFull,icon:Icon(full?Icons.fullscreen_exit:Icons.fullscreen))
          ])))
        ])))),
        if(error.isNotEmpty)Padding(padding:const EdgeInsets.all(8),child:Row(children:[Expanded(child:Text(error)),if(current!=null && !loading)TextButton(onPressed:()=>tune(current!),child:const Text('Retry'))])),
        if(!full)...[
          Padding(padding:const EdgeInsets.all(12),child:Row(children:[
            DropdownButton<String>(value:radio?radioSource:source,
              items:(radio?RadioFilter.presets.keys:sources.keys).map((s)=>DropdownMenuItem(value:s,child:Text(s))).toList(),
              onChanged:(s){if(s!=null){setState((){if(radio){radioSource=s;channels=[];}else{source=s;}});load();}}),
            const SizedBox(width:12),
            Expanded(child:TextField(key:ValueKey(radio),maxLength:radio?80:null, onChanged:(s){if(radio){searchRadio(s);}else{setState(()=>query=s);}},decoration:InputDecoration(counterText:'',hintText:radio?'Search stations':'Search channels',prefixIcon:const Icon(Icons.search))))
          ])),
          if(!radio && categories.isNotEmpty) SizedBox(height:48,child:ListView(scrollDirection:Axis.horizontal,children:[for(final g in ['',...categories]) Padding(padding:const EdgeInsets.symmetric(horizontal:4),child:ChoiceChip(label:Text(g.isEmpty?'All':g),selected:category==g,onSelected:(_)=>setState(()=>category=g)))])),
          if(loading)const LinearProgressIndicator(),
          Expanded(child:radio && visible.isEmpty && !loading && error.isEmpty
            ? const Center(child:Text('No matching HTTPS radio stations.'))
            : ListView.builder(itemCount:visible.length,itemBuilder:(context,i){final c=visible[i];return ListTile(selected:current?.url==c.url,leading:SizedBox(width:48,child:radio?const Icon(Icons.radio):Uri.tryParse(c.logo)?.scheme=='https'?Image.network(c.logo,fit:BoxFit.contain,errorBuilder:(_,__,___)=>const Icon(Icons.tv)):const Icon(Icons.tv)),title:Text(c.name),subtitle:Text(c.group),trailing:radio?null:IconButton(onPressed:()=>favorite(c),icon:Icon(favorites.contains(c.url)?Icons.star:Icons.star_border)),onTap:()=>tune(c));})),
          if(radio)const Padding(padding:EdgeInsets.all(6),child:Text('Directory: Radio Browser • Use authorized streams',style:TextStyle(fontSize:11)))
        ]
      ]))));
  }
}
