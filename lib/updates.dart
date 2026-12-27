import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const _repo = 'https://github.com/binesheb/OpenTV';
const _api = 'https://api.github.com/repos/binesheb/OpenTV/releases?per_page=30';
const _channel = MethodChannel('tech.bnsh.bnsh_tv/updates');
const maxApkBytes = 300 * 1024 * 1024;

bool get supportsUpdates => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

List<int>? versionParts(String value) {
  final match = RegExp(r'^v?(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})$').firstMatch(value);
  if (match == null) return null;
  return [for (var i = 1; i <= 3; i++) int.parse(match.group(i)!)];
}

int compareVersions(List<int> a, List<int> b) {
  for (var i = 0; i < 3; i++) {
    final diff = a[i].compareTo(b[i]);
    if (diff != 0) return diff;
  }
  return 0;
}

class AndroidRelease {
  const AndroidRelease(this.tag, this.notes, this.digest, this.size);
  final String tag, notes, digest;
  final int size;
}

/// Only a published, newer version with exactly one canonical APK and GitHub's
/// SHA-256 digest can be advertised. Android verifies the archive independently.
AndroidRelease? selectRelease(Object? response, String installed, {required bool previews}) {
  final current = versionParts(installed);
  if (current == null || response is! List) throw const FormatException('Invalid release metadata');
  AndroidRelease? best;
  for (final release in response) {
    if (release is! Map || release['draft'] != false ||
        release['published_at'] is! String ||
        (release['prerelease'] != false && !(previews && release['prerelease'] == true))) continue;
    final tag = release['tag_name'];
    if (tag is! String || !tag.startsWith('v')) continue;
    final version = versionParts(tag);
    if (version == null || compareVersions(version, current) <= 0) continue;
    final assets = release['assets'];
    if (assets is! List) continue;
    final name = 'OpenTV-Android-$tag.apk';
    final matches = assets.whereType<Map>().where((a) => a['name'] == name).toList();
    if (matches.length != 1) continue;
    final a = matches.single;
    final hash = a['digest'];
    final size = a['size'];
    if (a['state'] != 'uploaded' || a['browser_download_url'] != '$_repo/releases/download/$tag/$name' ||
        hash is! String || !RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(hash) ||
        size is! int || size <= 0 || size > maxApkBytes) continue;
    final notes = release['body'] is String ? release['body'] as String : '';
    final candidate = AndroidRelease(tag, notes.length > 12000 ? notes.substring(0, 12000) : notes, hash.substring(7), size);
    if (best == null || compareVersions(version, versionParts(best.tag)!) > 0) best = candidate;
  }
  return best;
}

Future<AndroidRelease?> fetchUpdate(String installed, bool previews, {http.Client? client}) async {
  final transport = client ?? http.Client();
  try {
    final request = http.Request('GET', Uri.parse(_api))
      ..followRedirects = false
      ..headers['Accept'] = 'application/vnd.github+json'
      ..headers['User-Agent'] = 'OpenTV-Android-Updater';
    final response = await transport.send(request).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) throw const FormatException('Release service unavailable');
    final bytes = <int>[];
    await for (final chunk in response.stream.timeout(const Duration(seconds: 15))) {
      if (bytes.length + chunk.length > 2 * 1024 * 1024) throw const FormatException('Release metadata too large');
      bytes.addAll(chunk);
    }
    return selectRelease(jsonDecode(utf8.decode(bytes)), installed, previews: previews);
  } finally {
    if (client == null) transport.close();
  }
}

/// Remains mounted when playback enters fullscreen, so automatic checks continue.
class UpdateAction extends StatefulWidget {
  const UpdateAction({super.key});
  @override
  State<UpdateAction> createState() => _UpdateActionState();
}

class _UpdateActionState extends State<UpdateAction> with WidgetsBindingObserver {
  SharedPreferences? _prefs;
  Timer? _timer;
  bool _automatic = true, _previews = true, _checking = false;
  bool _downloading = false, _ready = false, _dialog = false;
  AndroidRelease? _release;
  String _installed = '', _status = '';
  int _lastCheck = 0;
  double _progress = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final installed = await _channel.invokeMethod<String>('installedVersion');
      if (!mounted) return;
      setState(() {
        _prefs = prefs;
        _installed = installed ?? '';
        _automatic = prefs.getBool('update.automatic') ?? true;
        _previews = prefs.getBool('update.previews') ?? true;
      });
      _timer = Timer.periodic(const Duration(hours: 1), (_) => unawaited(_check()));
      await _check();
    } catch (_) {
      if (mounted) setState(() => _status = 'Update service unavailable.');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_check());
  }

  Future<void> _check({bool manual = false}) async {
    final prefs = _prefs;
    if (prefs == null || _checking || _downloading || _ready || _installed.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final last = _lastCheck;
    if (!manual && (!_automatic || (now >= last && now - last < const Duration(days: 1).inMilliseconds))) return;
    setState(() { _checking = true; _status = 'Checking for updates…'; });
    try {
      final candidate = await fetchUpdate(_installed, _previews);
      if (!mounted) return;
      final newlyAvailable = candidate != null && _release?.tag != candidate.tag;
      setState(() {
        _release = candidate;
        _status = candidate == null ? 'No compatible update found.' : '${candidate.tag} is available.';
      });
      _lastCheck = now;
      if (!manual && newlyAvailable && !_dialog) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
          content: Text('OpenTV ${candidate!.tag} is available.'),
          action: SnackBarAction(label: 'View', onPressed: () { if (mounted) unawaited(_show()); }),
        ));
      }
    } catch (_) {
      if (mounted) setState(() { _release = null; _status = 'Could not check for updates. Try again.'; });
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _download() async {
    final release = _release;
    if (release == null || _downloading || _ready) return;
    setState(() { _downloading = true; _progress = 0; _status = 'Downloading update…'; });
    final poll = Timer.periodic(const Duration(milliseconds: 400), (_) async {
      try {
        final progress = await _channel.invokeMethod<double>('progress');
        if (mounted && _downloading && progress != null) setState(() => _progress = progress.clamp(0.0, 1.0).toDouble());
      } catch (_) { /* Completion is reported by download. */ }
    });
    try {
      await _channel.invokeMethod<void>('download', {'tag': release.tag, 'digest': release.digest, 'size': release.size});
      if (mounted) setState(() { _ready = true; _status = 'Verified. Ready to install.'; });
    } on PlatformException catch (e) {
      if (mounted) setState(() => _status = e.message ?? 'Download failed.');
    } catch (_) {
      if (mounted) setState(() => _status = 'Download failed.');
    } finally {
      poll.cancel();
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _install() async {
    try {
      final launched = await _channel.invokeMethod<bool>('install');
      if (mounted) setState(() => _status = launched == true
          ? 'Confirm installation in Android.'
          : 'Allow installs from OpenTV in Android settings, then tap Install again.');
    } on PlatformException catch (e) {
      if (mounted) setState(() { if (e.code == 'VERIFY' || e.code == 'NOT_READY') _ready = false; _status = e.message ?? 'Installer unavailable.'; });
    }
  }

  Future<void> _discard() async {
    try {
      await _channel.invokeMethod<void>('discard');
      if (mounted) setState(() { _ready = false; _status = 'Downloaded update removed.'; });
    } catch (_) {
      if (mounted) setState(() => _status = 'Could not remove download.');
    }
  }

  Future<void> _setAutomatic(bool value) async {
    setState(() => _automatic = value);
    await _prefs?.setBool('update.automatic', value);
    if (value) await _check(manual: true);
  }

  Future<void> _setPreviews(bool value) async {
    setState(() { _previews = value; _release = null; });
    await _prefs?.setBool('update.previews', value);
    await _check(manual: true);
  }

  Future<void> _show() async {
    if (_dialog) return;
    _dialog = true;
    // Keep the modal in sync with the controller, without blocking playback.
    try {
      await showDialog<void>(context: context, builder: (_) => _UpdateDialog(controller: this));
    } finally {
      _dialog = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: _release == null ? 'App updates' : 'Update available',
    icon: Icon(_release == null ? Icons.system_update : Icons.system_update_alt, color: _release == null ? null : Colors.lightGreenAccent),
    onPressed: _show,
  );
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.controller});
  final _UpdateActionState controller;
  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  Timer? _refresh;
  @override
  void initState() {
    super.initState();
    _refresh = Timer.periodic(const Duration(milliseconds: 350), (_) { if (mounted) setState(() {}); });
  }
  @override
  void dispose() { _refresh?.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final release = c._release;
    final busy = c._checking || c._downloading || c._ready;
    return AlertDialog(
      title: const Text('App updates'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Installed: ${c._installed.isEmpty ? 'Unknown' : c._installed}'),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Automatic checks'), value: c._automatic,
          onChanged: c._prefs == null ? null : c._setAutomatic),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Include preview releases'), value: c._previews,
          onChanged: busy || c._prefs == null ? null : c._setPreviews),
        Text(c._status),
        if (release != null) ...[
          const SizedBox(height: 12),
          Text('${release.tag} · ${(release.size / 1048576).toStringAsFixed(1)} MB'),
          Text(release.notes),
        ],
        if (c._checking || c._downloading) LinearProgressIndicator(
          value: c._checking ? null : c._progress,
          semanticsLabel: c._checking ? 'Checking for updates' : 'Downloading update',
        ),
      ])),
      actions: [
        if (!busy) TextButton(onPressed: () => c._check(manual: true), child: const Text('Check now')),
        if (release != null && !busy) FilledButton(onPressed: c._download, child: const Text('Download')),
        if (c._downloading) TextButton(onPressed: () async { try { await _channel.invokeMethod<void>('cancel'); } catch (_) { /* Download completion reports failure. */ } }, child: const Text('Cancel')),
        if (c._ready) TextButton(onPressed: c._discard, child: const Text('Discard')),
        if (c._ready) FilledButton(onPressed: c._install, child: const Text('Install')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
      ],
    );
  }
}
