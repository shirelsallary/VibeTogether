// Behaviour probe against the Spotify Web API. Not app code.
//
// An interactive menu: every Spotify call is one you type. The access token
// lives only in memory and is never printed, logged or saved. results.txt
// gets labels (A1, R1, E1...), status codes and player fields only: no
// track names, IDs, device names or tokens.
//
// See README.md for how to run it and docs/spotify-api-notes.md for results.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

const _redirectPort = 8888;
const _redirectUri = 'http://127.0.0.1:$_redirectPort/callback';
const _accountsHost = 'accounts.spotify.com';
const _apiBase = 'https://api.spotify.com/v1';
const _resultsFile = 'results.txt';

const _scopes = [
  'user-top-read',
  'playlist-modify-private',
  'playlist-modify-public',
  'user-read-playback-state',
  'user-modify-playback-state',
  'user-library-modify',
  'user-follow-modify',
];

/// Labels in the order they are taken from the top tracks.
const _originalLabels = ['A1', 'A2', 'A3', 'A4', 'A5', 'A6'];
const _replacementLabels = ['R1', 'R2', 'R3', 'R4', 'R5', 'R6', 'R7', 'R8'];
const _extensionLabels = ['E1', 'E2'];

/// Tracks shorter than this are skipped, so seeking near the end leaves time
/// to act.
const _minTrackMs = 90 * 1000;

Future<void> main() async {
  final clientId = Platform.environment['SPOTIFY_CLIENT_ID'];
  if (clientId == null || clientId.isEmpty) {
    stderr.writeln(
      r'Set the client ID first: $env:SPOTIFY_CLIENT_ID = "<your client id>"',
    );
    exitCode = 64;
    return;
  }

  final log = ResultLog(File(_resultsFile));
  final auth = Auth(clientId);
  try {
    await auth.login();
  } on ProbeException catch (e) {
    stderr.writeln('Login failed: ${e.message}');
    exitCode = 1;
    return;
  }

  final spotifyAppVersion = _ask('Spotify app version on the phone: ');
  final androidVersion = _ask('Android version: ');
  log.header(spotifyAppVersion, androidVersion);

  final probe = Probe(SpotifyApi(auth, log), log);
  print('Logged in. Type "help" for commands.');
  await probe.loop();
  log.write('Run ended. Spotify calls: ${probe.api.callCount}');
  print('Results are in $_resultsFile. Paste that file, nothing else.');
}

String _ask(String prompt) {
  stdout.write(prompt);
  return (stdin.readLineSync() ?? '').trim();
}

class ProbeException implements Exception {
  ProbeException(this.message);
  final String message;
}

/// Writes time-stamped lines to the terminal and to results.txt.
class ResultLog {
  ResultLog(this._file);
  final File _file;

  void header(String spotifyVersion, String androidVersion) {
    final now = DateTime.now();
    _append('');
    _append('=== Spotify playback probe run, ${now.toIso8601String()} ===');
    _append('Spotify app version: ${_sanitize(spotifyVersion)}');
    _append('Android version: ${_sanitize(androidVersion)}');
  }

  void write(String line) {
    final stamped = '[${_time()}] ${_sanitize(line)}';
    print(stamped);
    _append(stamped);
  }

  void _append(String line) =>
      _file.writeAsStringSync('$line\n', mode: FileMode.append);

  static String _time() {
    final t = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }

  /// Removes Spotify IDs from anything written, including error messages.
  static String _sanitize(String text) => text
      .replaceAllMapped(
        RegExp(r'spotify:(\w+):[A-Za-z0-9]+'),
        (m) => 'spotify:${m[1]}:<id>',
      )
      .replaceAll(RegExp(r'\b[A-Za-z0-9]{22}\b'), '<id>');
}

/// Authorization Code with PKCE on a loopback redirect. No client secret.
class Auth {
  Auth(this._clientId);
  final String _clientId;
  final _http = HttpClient();

  String? _accessToken;
  String? _refreshToken;
  DateTime _expiresAt = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> login() async {
    final verifier = _randomString(64);
    final challenge = base64Url
        .encode(sha256.convert(ascii.encode(verifier)).bytes)
        .replaceAll('=', '');
    final state = _randomString(16);

    final server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      _redirectPort,
    );
    final authorizeUrl = Uri.https(_accountsHost, '/authorize', {
      'client_id': _clientId,
      'response_type': 'code',
      'redirect_uri': _redirectUri,
      'code_challenge_method': 'S256',
      'code_challenge': challenge,
      'state': state,
      'scope': _scopes.join(' '),
    });
    print('Opening the Spotify consent page in your browser...');
    print('If it does not open, copy this URL into the browser:');
    print(authorizeUrl);
    await _openBrowser(authorizeUrl);

    final String code;
    try {
      code = await _waitForCode(server, state);
    } finally {
      await server.close(force: true);
    }

    await _requestToken({
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': _redirectUri,
      'client_id': _clientId,
      'code_verifier': verifier,
    });
  }

  /// A valid access token, refreshed when it is about to expire (a full run
  /// takes longer than the one-hour token lifetime).
  Future<String> token() async {
    final soon = DateTime.now().add(const Duration(minutes: 2));
    if (_accessToken == null || soon.isAfter(_expiresAt)) {
      final refresh = _refreshToken;
      if (refresh == null) throw ProbeException('Not logged in.');
      await _requestToken({
        'grant_type': 'refresh_token',
        'refresh_token': refresh,
        'client_id': _clientId,
      });
    }
    return _accessToken!;
  }

  Future<String> _waitForCode(HttpServer server, String expectedState) async {
    await for (final request in server) {
      if (request.uri.path != '/callback') {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        continue;
      }
      final params = request.uri.queryParameters;
      final ok =
          params['state'] == expectedState &&
          params['error'] == null &&
          params['code'] != null;
      request.response
        ..headers.contentType = ContentType.html
        ..write(
          ok
              ? '<p>Logged in. You can close this tab.</p>'
              : '<p>Login failed. Check the terminal.</p>',
        );
      await request.response.close();
      if (params['state'] != expectedState) {
        throw ProbeException('State mismatch: login rejected.');
      }
      if (params['error'] != null) {
        throw ProbeException('Spotify returned "${params['error']}".');
      }
      if (params['code'] == null) {
        throw ProbeException('No authorization code in the redirect.');
      }
      return params['code']!;
    }
    throw ProbeException('The local login server closed unexpectedly.');
  }

  Future<void> _requestToken(Map<String, String> form) async {
    final request = await _http.postUrl(Uri.https(_accountsHost, '/api/token'));
    request.headers.contentType = ContentType(
      'application',
      'x-www-form-urlencoded',
    );
    request.write(Uri(queryParameters: form).query);
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode != 200) {
      // Never print the body: only the error code.
      final error = _tryDecode(body)?['error'];
      throw ProbeException(
        'Token request failed: ${response.statusCode} ${error ?? ''}',
      );
    }
    final json = jsonDecode(body) as Map<String, dynamic>;
    _accessToken = json['access_token'] as String;
    _refreshToken = (json['refresh_token'] as String?) ?? _refreshToken;
    final expiresIn = json['expires_in'] as int;
    _expiresAt = DateTime.now().add(Duration(seconds: expiresIn));
  }

  static Future<void> _openBrowser(Uri url) async {
    try {
      if (Platform.isWindows) {
        await Process.run('rundll32', [
          'url.dll,FileProtocolHandler',
          url.toString(),
        ]);
      } else if (Platform.isMacOS) {
        await Process.run('open', [url.toString()]);
      } else {
        await Process.run('xdg-open', [url.toString()]);
      }
    } on ProcessException {
      // The URL is printed above as a fallback.
    }
  }

  static String _randomString(int length) {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final random = Random.secure();
    return List.generate(
      length,
      (_) => chars[random.nextInt(chars.length)],
    ).join();
  }
}

Map<String, dynamic>? _tryDecode(String body) {
  if (body.isEmpty) return null;
  try {
    final decoded = jsonDecode(body);
    return decoded is Map<String, dynamic> ? decoded : null;
  } on FormatException {
    return null;
  }
}

class ApiResult {
  ApiResult(this.status, this.json);
  final int status;
  final Map<String, dynamic>? json;
  bool get ok => status >= 200 && status < 300;
}

/// Thin Web API client. Every call is counted and logged with a path
/// template (no IDs), its status and Spotify's error message if any.
class SpotifyApi {
  SpotifyApi(this._auth, this._log);
  final Auth _auth;
  final ResultLog _log;
  final _http = HttpClient();
  int callCount = 0;

  Future<ApiResult> call(
    String method,
    String path, {
    required String template,
    Map<String, String>? query,
    Object? body,
  }) async {
    final token = await _auth.token();
    final uri = Uri.parse('$_apiBase$path').replace(queryParameters: query);
    final request = await _http.openUrl(method, uri);
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    } else if (method != 'GET') {
      request.headers.contentLength = 0;
    }
    final response = await request.close();
    final text = await response.transform(utf8.decoder).join();
    callCount++;
    final json = _tryDecode(text);
    final error = json?['error'];
    final detail = switch (error) {
      {'message': final Object message, 'reason': final Object reason} =>
        ' ($message, $reason)',
      {'message': final Object message} => ' ($message)',
      final String code => ' ($code)',
      _ => '',
    };
    final retryAfter = response.headers.value('retry-after');
    _log.write(
      '#$callCount $method $template -> ${response.statusCode}$detail'
      '${retryAfter != null ? ' Retry-After: $retryAfter s' : ''}',
    );
    return ApiResult(response.statusCode, json);
  }
}

class Track {
  Track(this.label, this.name, this.artist, this.uri, this.durationMs);
  final String label;
  final String name;
  final String artist;
  final String uri;
  final int durationMs;
}

class PlayerState {
  PlayerState(this.track, this.progressMs);
  final Track? track;
  final int progressMs;
}

/// The test session: the labelled tracks, the playlist and its order as the
/// probe changed it.
class Probe {
  Probe(this.api, this._log);
  final SpotifyApi api;
  final ResultLog _log;

  final _tracks = <String, Track>{};
  final _order = <Track>[];
  final _unusedReplacements = <Track>[];
  final _unusedExtensions = <Track>[];
  String? _playlistId;
  String? _playlistUri;
  String? _deviceId;

  static const _help = '''
Commands (each Spotify call is counted):
  setup                 top tracks, create private playlist, add A1-A6 (3 calls)
  start                 play the playlist from A1 (1 call, +1 if no active device)
  status                GET /me/player, logged (1 call)
  near-end [seconds]    seek to N s before the end of the playing track, default 20 (2 calls)
  replace <labels...>   remove these tracks, insert the next R tracks in their place (2 calls)
  replace-current       status, then replace the playing track (3 calls)
  append                add the next E track at the end (1 call)
  play-last             play the last track, seek to 30 s before its end (2 calls)
  play-from <label>     play the playlist from this track (1 call)
  unfollow              remove the playlist from your library (1 call)
  refollow              add the playlist back to your library (1 call)
  new-playlist          fresh private playlist with the current order (2 calls)
  order                 show the playlist order (no call)
  tracks                show label -> track name, on screen only (no call)
  note <text>           write an observation to results.txt (no call)
  calls                 show the number of Spotify calls so far (no call)
  quit''';

  Future<void> loop() async {
    while (true) {
      stdout.write('> ');
      final line = stdin.readLineSync();
      if (line == null) return;
      final parts = line.trim().split(RegExp(r'\s+'));
      final command = parts.first.toLowerCase();
      final args = parts.skip(1).toList();
      if (command == 'quit' || command == 'exit') return;
      try {
        await _run(command, args, line.trim());
      } on ProbeException catch (e) {
        print('! ${e.message}');
      } on SocketException catch (e) {
        _log.write('Network error: ${e.message}');
      } on HttpException catch (e) {
        // Seen in both 2026-12-14 runs on the first call after an
        // 11-minute idle period: "Connection closed before full header was
        // received". Logged (same line as the run that produced the
        // results), not retried, so every call in results.txt was typed.
        _log.write('Network error: ${e.message}');
      }
    }
  }

  Future<void> _run(String command, List<String> args, String line) async {
    switch (command) {
      case '':
        return;
      case 'help':
        print(_help);
      case 'setup':
        await _setup();
      case 'start':
        await _play(0);
      case 'status':
        await _status();
      case 'near-end':
        final seconds = args.isEmpty ? 20 : int.tryParse(args.first);
        if (seconds == null) throw ProbeException('near-end takes seconds.');
        await _nearEnd(seconds);
      case 'replace':
        if (args.isEmpty) throw ProbeException('replace takes labels.');
        await _replace(args.map(_inPlaylist).toList());
      case 'replace-current':
        final state = await _status();
        final current = state?.track;
        if (current == null) {
          throw ProbeException('No track from the playlist is playing.');
        }
        await _replace([current]);
      case 'append':
        await _append();
      case 'play-last':
        _requirePlaylist();
        final last = _order.last;
        await _play(_order.length - 1);
        await Future<void>.delayed(const Duration(seconds: 2));
        await _seek(last.durationMs - 30 * 1000);
      case 'play-from':
        if (args.length != 1) throw ProbeException('play-from takes a label.');
        await _play(_order.indexOf(_inPlaylist(args.first)));
      case 'unfollow':
        await _library('DELETE');
      case 'refollow':
        await _library('PUT');
      case 'new-playlist':
        await _createPlaylist(List.of(_order));
      case 'order':
        print(_order.map((t) => t.label).join(' '));
      case 'tracks':
        for (final t in _tracks.values) {
          print('${t.label}  ${t.name} - ${t.artist}');
        }
      case 'note':
        _log.write('NOTE ${line.substring(4).trim()}');
      case 'calls':
        print('Spotify calls so far: ${api.callCount}');
      default:
        print('Unknown command. Type "help".');
    }
  }

  Future<void> _setup() async {
    if (_playlistId != null) throw ProbeException('Already set up.');
    final top = await api.call(
      'GET',
      '/me/top/tracks',
      template: 'GET /me/top/tracks',
      query: {'limit': '50'},
    );
    if (!top.ok) return;
    final items = (top.json?['items'] as List? ?? [])
        .cast<Map<String, dynamic>>()
        .where((t) => (t['duration_ms'] as int) >= _minTrackMs)
        .toList();
    final labels = [
      ..._originalLabels,
      ..._replacementLabels,
      ..._extensionLabels,
    ];
    if (items.length < labels.length) {
      throw ProbeException(
        'Need ${labels.length} top tracks of 90 s or more, got ${items.length}.',
      );
    }
    for (var i = 0; i < labels.length; i++) {
      final item = items[i];
      final artists = (item['artists'] as List)
          .map((a) => (a as Map<String, dynamic>)['name'])
          .join(', ');
      _tracks[labels[i]] = Track(
        labels[i],
        item['name'] as String,
        artists,
        item['uri'] as String,
        item['duration_ms'] as int,
      );
    }
    _unusedReplacements.addAll(_replacementLabels.map((l) => _tracks[l]!));
    _unusedExtensions.addAll(_extensionLabels.map((l) => _tracks[l]!));
    _log.write('Picked ${labels.length} tracks (${labels.join(' ')}).');
    print('On screen only, not in $_resultsFile:');
    await _run('tracks', const [], 'tracks');
    await _createPlaylist(_originalLabels.map((l) => _tracks[l]!).toList());
  }

  Future<void> _createPlaylist(List<Track> tracks) async {
    if (tracks.isEmpty) throw ProbeException('Run setup first.');
    final created = await api.call(
      'POST',
      '/me/playlists',
      template: 'POST /me/playlists (public: false)',
      body: {
        'name': 'VibeTogether probe test',
        'public': false,
        'description': 'Behaviour probe. Safe to remove.',
      },
    );
    if (!created.ok) return;
    _playlistId = created.json!['id'] as String;
    _playlistUri = created.json!['uri'] as String;
    _order.clear();
    final added = await api.call(
      'POST',
      '/playlists/$_playlistId/items',
      template: 'POST /playlists/{id}/items',
      body: {'uris': tracks.map((t) => t.uri).toList()},
    );
    if (added.ok) _order.addAll(tracks);
    _log.write('Playlist order: ${_order.map((t) => t.label).join(' ')}');
  }

  Future<void> _play(int position) async {
    _requirePlaylist();
    Future<ApiResult> play() => api.call(
      'PUT',
      '/me/player/play',
      template:
          'PUT /me/player/play (playlist, position $position'
          '${_deviceId != null ? ', device_id' : ''})',
      query: _deviceId != null ? {'device_id': _deviceId!} : null,
      body: {
        'context_uri': _playlistUri,
        'offset': {'position': position},
        'position_ms': 0,
      },
    );
    final result = await play();
    if (result.status == 404 && _deviceId == null) {
      final devices = await api.call(
        'GET',
        '/me/player/devices',
        template: 'GET /me/player/devices',
      );
      final list = (devices.json?['devices'] as List? ?? [])
          .cast<Map<String, dynamic>>();
      _log.write(
        'Devices: ${list.map((d) => '${d['type']} active=${d['is_active']}').join('; ')}',
      );
      final phone = list.where((d) => d['type'] == 'Smartphone').toList();
      if (phone.length != 1) {
        throw ProbeException(
          'Need exactly one smartphone device; open Spotify on the phone.',
        );
      }
      _deviceId = phone.single['id'] as String;
      await play();
    }
  }

  Future<PlayerState?> _status() async {
    final result = await api.call(
      'GET',
      '/me/player',
      template: 'GET /me/player',
    );
    final json = result.json;
    if (!result.ok) return null;
    if (result.status == 204 || json == null) {
      _log.write('  status: empty (no player state)');
      return null;
    }
    final item = json['item'] as Map<String, dynamic>?;
    final context = json['context'] as Map<String, dynamic>?;
    final device = json['device'] as Map<String, dynamic>?;
    final progress = json['progress_ms'] as int? ?? 0;
    final track = item == null ? null : _byUri(item['uri'] as String?);
    final itemLabel = item == null ? 'none' : (track?.label ?? 'foreign');
    final duration = item?['duration_ms'] as int?;
    final contextLabel = context == null
        ? 'none'
        : (context['uri'] == _playlistUri ? 'test playlist' : 'other');
    _log.write(
      '  status: item=$itemLabel '
      'progress=${_mmss(progress)}/${duration == null ? '?' : _mmss(duration)} '
      'is_playing=${json['is_playing']} context=$contextLabel '
      'type=${json['currently_playing_type']} '
      'repeat=${json['repeat_state']} shuffle=${json['shuffle_state']} '
      'device=${device?['type']} active=${device?['is_active']}',
    );
    return PlayerState(track, progress);
  }

  Future<void> _nearEnd(int seconds) async {
    final state = await _status();
    final track = state?.track;
    if (track == null) {
      throw ProbeException('No track from the playlist is playing.');
    }
    await _seek(track.durationMs - seconds * 1000);
  }

  Future<void> _seek(int positionMs) async {
    await api.call(
      'PUT',
      '/me/player/seek',
      template: 'PUT /me/player/seek (${_mmss(positionMs)})',
      query: {
        'position_ms': '${max(0, positionMs)}',
        if (_deviceId != null) 'device_id': _deviceId!,
      },
    );
  }

  Future<void> _replace(List<Track> removed) async {
    if (_unusedReplacements.length < removed.length) {
      throw ProbeException('Not enough unused R tracks left.');
    }
    final position = removed.map(_order.indexOf).reduce(min);
    final inserted = _unusedReplacements.take(removed.length).toList();
    final delete = await api.call(
      'DELETE',
      '/playlists/$_playlistId/items',
      template:
          'DELETE /playlists/{id}/items '
          '(${removed.map((t) => t.label).join(' ')})',
      body: {
        'items': [
          for (final t in removed) {'uri': t.uri},
        ],
      },
    );
    if (!delete.ok) return;
    _order.removeWhere(removed.contains);
    final add = await api.call(
      'POST',
      '/playlists/$_playlistId/items',
      template:
          'POST /playlists/{id}/items '
          '(${inserted.map((t) => t.label).join(' ')} at $position)',
      body: {'uris': inserted.map((t) => t.uri).toList(), 'position': position},
    );
    if (add.ok) {
      _order.insertAll(position, inserted);
      _unusedReplacements.removeRange(0, inserted.length);
    }
    _log.write('Playlist order: ${_order.map((t) => t.label).join(' ')}');
  }

  Future<void> _append() async {
    _requirePlaylist();
    if (_unusedExtensions.isEmpty) throw ProbeException('No E tracks left.');
    final track = _unusedExtensions.first;
    final result = await api.call(
      'POST',
      '/playlists/$_playlistId/items',
      template: 'POST /playlists/{id}/items (${track.label} at end)',
      body: {
        'uris': [track.uri],
      },
    );
    if (result.ok) {
      _order.add(track);
      _unusedExtensions.removeAt(0);
    }
    _log.write('Playlist order: ${_order.map((t) => t.label).join(' ')}');
  }

  Future<void> _library(String method) async {
    _requirePlaylist();
    await api.call(
      method,
      '/me/library',
      template: '$method /me/library (test playlist URI)',
      query: {'uris': _playlistUri!},
    );
  }

  Track _inPlaylist(String label) {
    final track = _tracks[label.toUpperCase()];
    if (track == null || !_order.contains(track)) {
      throw ProbeException(
        '$label is not in the playlist. Order: '
        '${_order.map((t) => t.label).join(' ')}',
      );
    }
    return track;
  }

  Track? _byUri(String? uri) {
    for (final t in _tracks.values) {
      if (t.uri == uri) return t;
    }
    return null;
  }

  void _requirePlaylist() {
    if (_playlistId == null) throw ProbeException('Run setup first.');
  }

  static String _mmss(int ms) {
    final s = (ms / 1000).round();
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }
}
