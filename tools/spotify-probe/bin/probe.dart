// Behaviour probe against the Spotify Web API. Not app code.
//
// An interactive menu: every Spotify call is one you type. The access token
// lives only in memory and is never printed, logged or saved. results.txt
// gets labels (A1, R1, E1...), status codes and player fields only: no
// track names, IDs, device names or tokens.
//
// Two extra modes (definition §14 item 20):
// - `dart run bin/probe.dart client-credentials`: test (b), no user login.
//   Asks for the client secret with hidden input (or reads
//   SPOTIFY_CLIENT_SECRET or a local, gitignored client_secret.txt); logs
//   HTTP status codes only.
// - SPOTIFY_PROBE_SCOPES overrides the requested scopes (test (a) checks
//   that playlist-read-private is NOT among the granted ones).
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

/// Requested by default. Since 2026-12-17 this includes
/// playlist-read-private, which the app now requests too (ADR 0005 §8.1
/// item 10) and which `GET /me/playlists` in test (h) needs. To re-run
/// test (a), set SPOTIFY_PROBE_SCOPES to a list without it.
const _defaultScopes = [
  'playlist-read-private',
  'user-top-read',
  'playlist-modify-private',
  'playlist-modify-public',
  'user-read-playback-state',
  'user-modify-playback-state',
  'user-library-modify',
  'user-follow-modify',
];

/// Local file the client-credentials mode may read the secret from. It is
/// gitignored and never printed.
const _clientSecretFile = 'client_secret.txt';

/// A made-up search query for test (b). Only the HTTP status matters.
const _madeUpQuery = 'vibetogether probe zqxjv';

/// The scopes to request: SPOTIFY_PROBE_SCOPES (space-separated) if set,
/// otherwise [_defaultScopes].
List<String> _requestedScopes() {
  final override = Platform.environment['SPOTIFY_PROBE_SCOPES']?.trim();
  if (override == null || override.isEmpty) return _defaultScopes;
  return override.split(RegExp(r'\s+'));
}

/// Labels in the order they are taken from the top tracks.
const _originalLabels = ['A1', 'A2', 'A3', 'A4', 'A5', 'A6'];
const _replacementLabels = ['R1', 'R2', 'R3', 'R4', 'R5', 'R6', 'R7', 'R8'];
const _extensionLabels = ['E1', 'E2'];

/// Tracks shorter than this are skipped, so seeking near the end leaves time
/// to act.
const _minTrackMs = 90 * 1000;

Future<void> main(List<String> args) async {
  final clientId = Platform.environment['SPOTIFY_CLIENT_ID'];
  if (clientId == null || clientId.isEmpty) {
    stderr.writeln(
      r'Set the client ID first: $env:SPOTIFY_CLIENT_ID = "<your client id>"',
    );
    exitCode = 64;
    return;
  }

  final log = ResultLog(File(_resultsFile));
  if (args.isNotEmpty && args.first == 'client-credentials') {
    await clientCredentialsCheck(clientId, log);
    return;
  }
  final auth = Auth(clientId, log);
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

  log.write('Requested scopes: ${_requestedScopes().join(' ')}');
  log.write('Granted scopes: ${auth.grantedScopes.join(' ')}');
  final probe = Probe(SpotifyApi(auth, log), log, auth);
  print('Logged in. Type "help" for commands.');
  await probe.loop();
  log.write('Run ended. Spotify calls: ${probe.api.callCount}');
  print(
    'Results are in $_resultsFile. It stays on this computer: report only '
    'the lines a test asks for. Track names shown on screen are not for '
    'copying anywhere.',
  );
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
    _start('Spotify playback probe run');
    _append('Spotify app version: ${_sanitize(spotifyVersion)}');
    _append('Android version: ${_sanitize(androidVersion)}');
  }

  void _start(String title) {
    final now = DateTime.now();
    _append('');
    _append('=== $title, ${now.toIso8601String()} ===');
  }

  /// Header for a run without the playback questions (client-credentials
  /// mode).
  void headerOnly(String title) => _start(title);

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
  Auth(this._clientId, this._log);
  final String _clientId;
  final ResultLog _log;
  final _http = HttpClient();

  /// The scopes Spotify granted, from the token response's `scope` field.
  /// Scope names are not sensitive, so they are logged.
  List<String> grantedScopes = const [];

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
      'scope': _requestedScopes().join(' '),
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
    final scope = json['scope'] as String?;
    if (scope != null) {
      grantedScopes = scope.split(' ').where((x) => x.isNotEmpty).toList();
    } else if (grantedScopes.isEmpty) {
      _log.write('Token response has no scope field.');
    }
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

/// Test (b), definition §14 item 20: a Client Credentials token and one
/// `GET /search` with a made-up query and limit 1. Logs HTTP status codes
/// (and the token endpoint's error code) only: no response body is decoded
/// for the search, printed or stored. The client secret is never printed.
Future<void> clientCredentialsCheck(String clientId, ResultLog log) async {
  final secret = _readClientSecret();
  if (secret == null) {
    stderr.writeln('No client secret given.');
    exitCode = 64;
    return;
  }
  log.headerOnly('Client Credentials check (definition §14 item 20 (b))');
  final http = HttpClient();
  try {
    final tokenRequest = await http.postUrl(
      Uri.https(_accountsHost, '/api/token'),
    );
    final basic = base64.encode(utf8.encode('$clientId:$secret'));
    tokenRequest.headers
      ..set(HttpHeaders.authorizationHeader, 'Basic $basic')
      ..contentType = ContentType('application', 'x-www-form-urlencoded');
    tokenRequest.write('grant_type=client_credentials');
    final tokenResponse = await tokenRequest.close();
    final tokenBody = await tokenResponse.transform(utf8.decoder).join();
    if (tokenResponse.statusCode != 200) {
      final error = _tryDecode(tokenBody)?['error'];
      log.write(
        'POST /api/token (client_credentials) -> '
        '${tokenResponse.statusCode}${error is String ? ' ($error)' : ''}',
      );
      return;
    }
    log.write('POST /api/token (client_credentials) -> 200');
    final token =
        (jsonDecode(tokenBody) as Map<String, dynamic>)['access_token']
            as String;

    final searchUri = Uri.parse('$_apiBase/search').replace(
      queryParameters: {'q': _madeUpQuery, 'type': 'track', 'limit': '1'},
    );
    final search = await http.getUrl(searchUri);
    search.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    final searchResponse = await search.close();
    // Drain without decoding: only the status is recorded.
    await searchResponse.drain<void>();
    final retryAfter = searchResponse.headers.value('retry-after');
    log.write(
      'GET /search (made-up query, type=track, limit=1) -> '
      '${searchResponse.statusCode}'
      '${retryAfter != null ? ' Retry-After: $retryAfter s' : ''}',
    );
  } on IOException catch (e) {
    log.write('Network error: ${e.runtimeType}');
  } finally {
    http.close(force: true);
  }
  print('Results are in $_resultsFile. Report the status codes only.');
}

/// The client secret, never from code or the repo: SPOTIFY_CLIENT_SECRET if
/// set, else the local, gitignored [_clientSecretFile], else a hidden
/// prompt (echo off). The prompt is the recommended way: a secret typed into
/// a PowerShell command line is saved in the PSReadLine history file.
String? _readClientSecret() {
  final fromEnv = Platform.environment['SPOTIFY_CLIENT_SECRET']?.trim();
  if (fromEnv != null && fromEnv.isNotEmpty) return fromEnv;
  final file = File(_clientSecretFile);
  if (file.existsSync()) {
    final fromFile = file.readAsStringSync().trim();
    if (fromFile.isNotEmpty) return fromFile;
  }
  if (!stdin.hasTerminal) return null;
  stdout.write('Client secret (input hidden): ');
  final echo = stdin.echoMode;
  stdin.echoMode = false;
  try {
    final typed = (stdin.readLineSync() ?? '').trim();
    return typed.isEmpty ? null : typed;
  } finally {
    stdin.echoMode = echo;
    stdout.writeln();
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
  Probe(this.api, this._log, this._auth);
  final SpotifyApi api;
  final ResultLog _log;
  final Auth _auth;

  final _tracks = <String, Track>{};
  final _order = <Track>[];
  final _unusedReplacements = <Track>[];
  final _unusedExtensions = <Track>[];

  /// Labels for tracks the probe didn't pick (queued by hand, Jam guests,
  /// Autoplay): X1, X2... in the order first seen. The URI stays in memory.
  final _foreign = <String, String>{};
  String? _markerPlaylistId;
  String? _marker;
  String? _playlistId;
  String? _playlistUri;
  String? _deviceId;
  String? _collabPlaylistId;

  static const _help = '''
Commands (each Spotify call is counted):
  setup                 top tracks, create private playlist, add A1-A6 (3 calls)
  start                 play the playlist from A1 (1 call, +1 if no active device)
  status                GET /me/player, logged (1 call)
  near-end [seconds]    seek to N s before the end of the playing track, default 20 (2 calls)
  replace <labels...>   remove these tracks, insert the next R tracks in their place (2 calls)
  replace-current       status, then replace the playing track (3 calls)
  append                add the next E track at the end (1 call)
  queue                 test (h): GET /me/player/queue; logs labels of the
                        playing item and every queue item, and the count (1 call)
  playlist-order        test (h): GET /playlists/{id}; logs the playlist's
                        order as labels and whether it matches the probe's (1 call)
  marker-test           test (h6): new playlist with a random marker in its
                        description, plus A1; GET /playlists/{id} and
                        GET /me/playlists (paged); logs only "marker
                        returned: yes/no" for each (3 calls + 1 per page)
  marker-recheck        test (h6): the two reads again, e.g. minutes later
  move <label> <after>  test (g1): reorder call, move one track to right
                        after another (1 call)
  plan-edit <labels...> test (g2): make the part after the playing track
                        exactly these labels, without deleting first:
                        insert new R tracks after the playing track, delete
                        the tracks that left, reorder the rest; asks what the
                        phone showed after each step (status + 3 or more calls)
  play-last             play the last track, seek to 30 s before its end (2 calls)
  play-from <label>     play the playlist from this track (1 call)
  unfollow              remove the playlist from your library (1 call)
  refollow              add the playlist back to your library (1 call)
  new-playlist          fresh private playlist with the current order (2 calls)
  read-playlist         test (a): GET /playlists/{id}, logs only whether items
                        came back and how they are paged (1 call)
  me                    test (c): GET /me, logs only which ID fields exist (1 call)
  public-test           test (d): new playlist with public: false, GET, PUT
                        public: false, GET; logs status and "public" (5 calls)
  public-unfollow       test (e): new playlist with public: false, DELETE
                        /me/library, GET; logs status and "public" (4 calls)
  collab-test           test (f), part 1: new playlist with collaborative: true
                        and public: false, GET; logs status, "public" and
                        "collaborative" (3 calls)
  collab-unset          test (f), part 2: PUT collaborative: false and public:
                        true on that playlist, GET; on 403, two PUTs
                        (collaborative: false, then public: true), each
                        followed by a GET; same logging (2 calls, 6 on 403)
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
      case 'queue':
        await _queue();
      case 'playlist-order':
        await _playlistOrder();
      case 'marker-test':
        await _markerTest();
      case 'marker-recheck':
        await _markerReads();
      case 'move':
        if (args.length != 2) {
          throw ProbeException('move takes a label and the label to follow.');
        }
        await _move(_inPlaylist(args[0]), _inPlaylist(args[1]));
      case 'plan-edit':
        if (args.isEmpty) throw ProbeException('plan-edit takes labels.');
        await _planEdit(args.map((a) => a.toUpperCase()).toList());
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
      case 'read-playlist':
        await _readPlaylist();
      case 'me':
        await _me();
      case 'public-test':
        await _publicTest();
      case 'public-unfollow':
        await _publicUnfollow();
      case 'collab-test':
        await _collabTest();
      case 'collab-unset':
        await _collabUnset();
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
    final itemLabel = item == null ? 'none' : _labelFor(item['uri'] as String?);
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

  /// Test (g1): one reorder call (`PUT /playlists/{id}/items` with
  /// `range_start` and `insert_before`), moving [track] to right after
  /// [after]. Logs the status only.
  Future<bool> _move(Track track, Track after) async {
    _requirePlaylist();
    final from = _order.indexOf(track);
    final to = _order.indexOf(after) + 1;
    if (from == to || from == to - 1) {
      throw ProbeException('${track.label} already follows ${after.label}.');
    }
    return _reorder(from, to);
  }

  /// Moves the item at [from] so it lands before the item now at [before]
  /// (Spotify's `insert_before` counts positions before the move).
  Future<bool> _reorder(int from, int before) async {
    final moved = _order[from];
    final result = await api.call(
      'PUT',
      '/playlists/$_playlistId/items',
      template:
          'PUT /playlists/{id}/items (reorder ${moved.label}: '
          'range_start $from, insert_before $before)',
      body: {'range_start': from, 'insert_before': before, 'range_length': 1},
    );
    if (result.ok) {
      _order.removeAt(from);
      _order.insert(before > from ? before - 1 : before, moved);
    }
    _log.write('Playlist order: ${_order.map((t) => t.label).join(' ')}');
    return result.ok;
  }

  /// Test (g2): the insert-first edit of ADR 0005. Makes the part after the
  /// playing track exactly [plan], never leaving it empty: (1) insert the
  /// new tracks (unused R labels) right after the playing track, in plan
  /// order, in one call; (2) delete the tracks that left the plan, by URI,
  /// in one call; (3) reorder the rest into plan order, one call per move.
  /// After each step it asks what the phone's queue showed and when, and
  /// writes the answer as a NOTE.
  Future<void> _planEdit(List<String> plan) async {
    _requirePlaylist();
    if (plan.toSet().length != plan.length) {
      throw ProbeException('A label appears twice in the plan.');
    }
    final state = await _status();
    final current = state?.track;
    if (current == null || !_order.contains(current)) {
      throw ProbeException('No track from the playlist is playing.');
    }
    final base = _order.indexOf(current) + 1;
    final upcoming = _order.sublist(base);
    final target = <Track>[];
    final added = <Track>[];
    for (final label in plan) {
      final track = _tracks[label];
      if (track != null && upcoming.contains(track)) {
        target.add(track);
      } else if (track != null && _unusedReplacements.contains(track)) {
        target.add(track);
        added.add(track);
      } else {
        throw ProbeException(
          '$label is neither after the playing track nor an unused R track. '
          'Order: ${_order.map((t) => t.label).join(' ')}',
        );
      }
    }
    final leaving = upcoming.where((t) => !target.contains(t)).toList();
    _log.write(
      'plan-edit after ${current.label}: '
      '${upcoming.map((t) => t.label).join(' ')} -> '
      '${target.map((t) => t.label).join(' ')} '
      '(insert ${added.map((t) => t.label).join(' ')}; '
      'delete ${leaving.map((t) => t.label).join(' ')})',
    );

    if (added.isNotEmpty) {
      final insert = await api.call(
        'POST',
        '/playlists/$_playlistId/items',
        template:
            'POST /playlists/{id}/items '
            '(${added.map((t) => t.label).join(' ')} at $base)',
        body: {'uris': added.map((t) => t.uri).toList(), 'position': base},
      );
      if (!insert.ok) return;
      _order.insertAll(base, added);
      _unusedReplacements.removeWhere(added.contains);
      _log.write('Playlist order: ${_order.map((t) => t.label).join(' ')}');
      _askWhatPhoneShowed('insert');
    }

    if (leaving.isNotEmpty) {
      final delete = await api.call(
        'DELETE',
        '/playlists/$_playlistId/items',
        template:
            'DELETE /playlists/{id}/items '
            '(${leaving.map((t) => t.label).join(' ')})',
        body: {
          'items': [
            for (final t in leaving) {'uri': t.uri},
          ],
        },
      );
      if (!delete.ok) return;
      _order.removeWhere(leaving.contains);
      _log.write('Playlist order: ${_order.map((t) => t.label).join(' ')}');
      _askWhatPhoneShowed('delete');
    }

    // Place each planned track in turn; a track already in place costs
    // nothing. Not the fewest possible moves, which is fine for a probe.
    for (var i = 0; i < target.length; i++) {
      final from = _order.indexOf(target[i]);
      if (from == base + i) continue;
      if (!await _reorder(from, base + i)) return;
      _askWhatPhoneShowed('reorder ${target[i].label}');
    }
    _log.write('plan-edit done. Next: near-end and status per track.');
  }

  /// Asks the owner what the phone's queue showed after a step and how many
  /// seconds it took, and logs the answer. Enter skips.
  void _askWhatPhoneShowed(String step) {
    stdout.write(
      'After $step: what does the phone show as next, and after how many '
      'seconds? (labels only, Enter to skip) ',
    );
    final answer = stdin.readLineSync()?.trim() ?? '';
    if (answer.isNotEmpty) _log.write('NOTE after $step: $answer');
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

  /// Test (a), definition §14 item 20: can `GET /playlists/{id}` read the
  /// owner's own private playlist without playlist-read-private, and are
  /// the items paged? Logs presence, counts and paging fields only.
  Future<void> _readPlaylist() async {
    _requirePlaylist();
    final hasReadScope = _auth.grantedScopes.contains('playlist-read-private');
    _log.write(
      'Test (a): playlist-read-private granted: ${hasReadScope ? 'yes' : 'no'}'
      '${hasReadScope ? ' (result does not answer test (a))' : ''}',
    );
    final result = await api.call(
      'GET',
      '/playlists/$_playlistId',
      template: 'GET /playlists/{id} (test playlist)',
    );
    if (!result.ok) return;
    final json = result.json ?? const <String, dynamic>{};
    final items = json['items'];
    _log.write(
      '  public=${json['public']} items key: '
      '${json.containsKey('items') ? 'yes' : 'no'}, '
      'tracks key: ${json.containsKey('tracks') ? 'yes' : 'no'}',
    );
    if (items is Map<String, dynamic>) {
      final page = items['items'];
      _log.write(
        '  items is a paging object: limit=${items['limit']} '
        'offset=${items['offset']} total=${items['total']} '
        'next=${items['next'] == null ? 'null' : 'present'} '
        'entries returned=${page is List ? page.length : 'none'} '
        '(playlist holds ${_order.length})',
      );
    } else if (items is List) {
      _log.write('  items is a plain list: ${items.length} entries');
    } else {
      _log.write('  items: ${items == null ? 'absent or null' : 'other type'}');
    }
  }

  /// Test (d), definition §14: is `public: false` applied on create, and
  /// after `PUT /playlists/{id}` with `public: false`? Logs status codes and
  /// the `public` field only. Check the playlist in the Spotify app after.
  Future<void> _publicTest() async {
    final id = await _publicTestPlaylist('d');
    if (id == null) return;
    await _logPublic(id, 'after create');
    final put = await api.call(
      'PUT',
      '/playlists/$id',
      template: 'PUT /playlists/{id} (public: false) (test d)',
      body: {'public': false},
    );
    if (!put.ok) return;
    await _logPublic(id, 'after PUT public: false');
    print(
      'Now check playlist "(test d)" in the Spotify app: public or private?',
    );
  }

  /// Test (e), definition §14: a fresh playlist created with
  /// `public: false`, then removed from the library. Logs status codes and
  /// the `public` field only. Check your public profile after.
  Future<void> _publicUnfollow() async {
    final id = await _publicTestPlaylist('e');
    if (id == null) return;
    await api.call(
      'DELETE',
      '/me/library',
      template: 'DELETE /me/library (test e playlist URI)',
      query: {'uris': 'spotify:playlist:$id'},
    );
    await _logPublic(id, 'after DELETE /me/library');
    print('Now check whether "(test e)" appears on your public profile.');
  }

  /// Test (f), part 1, definition §14: a playlist created with
  /// `collaborative: true` and `public: false`. The docs say a collaborative
  /// playlist can't be public (notes §1.6, S22). Logs status codes and the
  /// `public` and `collaborative` fields only. Check the app and the public
  /// profile after.
  Future<void> _collabTest() async {
    if (_collabPlaylistId != null) {
      throw ProbeException('collab-test already ran; next is collab-unset.');
    }
    final id = await _publicTestPlaylist('f', collaborative: true);
    if (id == null) return;
    _collabPlaylistId = id;
    await _logPublic(id, 'after create', collaborative: true);
    print(
      'Now check playlist "(test f)" in the Spotify app: public or private, '
      'and is it on your public profile? Then type collab-unset.',
    );
  }

  /// Test (f), part 2: one `PUT /playlists/{id}` with `collaborative: false`
  /// and `public: true` on the test (f) playlist, then a GET. If that PUT
  /// returns `403` (S22: switching between collaborative and public returns
  /// `403`), it tries two PUTs instead, first `collaborative: false`, then
  /// `public: true`, with a GET after each. Same logging.
  Future<void> _collabUnset() async {
    final id = _collabPlaylistId;
    if (id == null) throw ProbeException('Run collab-test first.');
    final put = await api.call(
      'PUT',
      '/playlists/$id',
      template:
          'PUT /playlists/{id} (collaborative: false, public: true) (test f)',
      body: {'collaborative': false, 'public': true},
    );
    if (put.ok) {
      await _logPublic(id, 'after combined PUT', collaborative: true);
    } else if (put.status == 403) {
      _log.write('  test f: combined PUT 403, trying two separate PUTs');
      await api.call(
        'PUT',
        '/playlists/$id',
        template: 'PUT /playlists/{id} (collaborative: false) (test f)',
        body: {'collaborative': false},
      );
      await _logPublic(
        id,
        'after PUT collaborative: false',
        collaborative: true,
      );
      await api.call(
        'PUT',
        '/playlists/$id',
        template: 'PUT /playlists/{id} (public: true) (test f)',
        body: {'public': true},
      );
      await _logPublic(id, 'after PUT public: true', collaborative: true);
    } else {
      return;
    }
    print('Now check playlist "(test f)" in the Spotify app again.');
  }

  /// Creates a playlist with `public: false` (and `collaborative: true` if
  /// asked) and adds A1, so it isn't empty (an empty playlist may not show
  /// on a profile). Logs the `public` value, and `collaborative` if asked,
  /// from the create response. Needs `setup` first, for A1.
  Future<String?> _publicTestPlaylist(
    String test, {
    bool collaborative = false,
  }) async {
    final a1 = _tracks['A1'];
    if (a1 == null)
      throw ProbeException('Run setup first (test $test adds A1).');
    final created = await api.call(
      'POST',
      '/me/playlists',
      template: collaborative
          ? 'POST /me/playlists (collaborative: true, public: false) '
                '(test $test)'
          : 'POST /me/playlists (public: false) (test $test)',
      body: {
        'name': 'VibeTogether probe (test $test)',
        'public': false,
        if (collaborative) 'collaborative': true,
        'description': 'Behaviour probe. Safe to remove.',
      },
    );
    if (!created.ok) return null;
    final id = created.json!['id'] as String;
    _log.write(
      '  test $test: public in create response = ${created.json!['public']}',
    );
    if (collaborative) {
      _log.write(
        '  test $test: collaborative in create response = '
        '${created.json!['collaborative']}',
      );
    }
    await api.call(
      'POST',
      '/playlists/$id/items',
      template: 'POST /playlists/{id}/items (A1) (test $test)',
      body: {
        'uris': [a1.uri],
      },
    );
    return id;
  }

  /// GETs the playlist and logs `public` (and `collaborative` if asked),
  /// nothing else from the response.
  Future<void> _logPublic(
    String id,
    String when, {
    bool collaborative = false,
  }) async {
    final result = await api.call(
      'GET',
      '/playlists/$id',
      template: 'GET /playlists/{id} ($when)',
    );
    if (!result.ok) return;
    _log.write('  public $when = ${result.json?['public']}');
    if (collaborative) {
      _log.write('  collaborative $when = ${result.json?['collaborative']}');
    }
  }

  /// Test (c), definition §14 item 20: does `GET /me` carry `account_id`?
  /// Logs which fields exist, never their values.
  Future<void> _me() async {
    final result = await api.call('GET', '/me', template: 'GET /me');
    if (!result.ok) return;
    final json = result.json ?? const <String, dynamic>{};
    String has(String key) =>
        json[key] is String && (json[key] as String).isNotEmpty ? 'yes' : 'no';
    _log.write(
      '  account_id present: ${has('account_id')}, id present: ${has('id')}',
    );
  }

  /// A probe label for any URI: A1-A6, R1-R8, E1-E2, or X1, X2... for a
  /// track the probe didn't pick. Never logs the URI itself.
  String _labelFor(String? uri) {
    if (uri == null) return 'none';
    final known = _byUri(uri);
    if (known != null) return known.label;
    return _foreign.putIfAbsent(uri, () => 'X${_foreign.length + 1}');
  }

  /// Test (h): what the play queue holds. Logs labels and the count only.
  Future<void> _queue() async {
    final result = await api.call(
      'GET',
      '/me/player/queue',
      template: 'GET /me/player/queue',
    );
    if (!result.ok || result.json == null) return;
    final json = result.json!;
    final playing = json['currently_playing'] as Map<String, dynamic>?;
    final queue = (json['queue'] as List? ?? []).cast<Map<String, dynamic>?>();
    _log.write(
      '  queue: currently_playing=${_labelFor(playing?['uri'] as String?)} '
      'items=${queue.length}: '
      '${queue.map((t) => _labelFor(t?['uri'] as String?)).join(' ')}',
    );
    _log.write(
      '  playlist order (probe): ${_order.map((t) => t.label).join(' ')}',
    );
  }

  /// Test (h): the playlist's real order, as labels. Up to 100 items, which
  /// is enough for the probe's playlist.
  Future<void> _playlistOrder() async {
    _requirePlaylist();
    final result = await api.call(
      'GET',
      '/playlists/$_playlistId',
      template: 'GET /playlists/{id} (test playlist order)',
    );
    if (!result.ok) return;
    final page = result.json?['items'];
    final entries = page is Map<String, dynamic>
        ? (page['items'] as List? ?? [])
        : const <Object?>[];
    final labels = <String>[];
    for (final entry in entries.cast<Map<String, dynamic>?>()) {
      final item = (entry?['item'] ?? entry?['track']) as Map<String, dynamic>?;
      labels.add(item == null ? 'null' : _labelFor(item['uri'] as String?));
    }
    final expected = _order.map((t) => t.label).toList();
    final same =
        labels.length == expected.length &&
        Iterable<int>.generate(
          labels.length,
        ).every((i) => labels[i] == expected[i]);
    _log.write(
      '  playlist (Spotify): ${labels.length} entries: ${labels.join(' ')} '
      '(matches probe order: ${same ? 'yes' : 'no'})',
    );
  }

  /// Test (h6), ADR 0005 question 11: is a marker in our own new
  /// playlist's description returned? Creates a playlist named
  /// "VibeTogether probe (test h)" with a random marker, adds A1 (as the
  /// app adds tracks right after creating), then reads it back.
  Future<void> _markerTest() async {
    final a1 = _tracks['A1'];
    if (a1 == null) throw ProbeException('Run setup first (test h adds A1).');
    if (_markerPlaylistId != null) {
      throw ProbeException('marker-test already ran; use marker-recheck.');
    }
    final random = Random.secure();
    final marker =
        'vtp${List.generate(12, (_) => random.nextInt(16).toRadixString(16)).join()}';
    final created = await api.call(
      'POST',
      '/me/playlists',
      template:
          'POST /me/playlists (public: false, description with marker) '
          '(test h)',
      body: {
        'name': 'VibeTogether probe (test h)',
        'public': false,
        'description': 'Behaviour probe. Safe to remove. $marker',
      },
    );
    if (!created.ok) return;
    _markerPlaylistId = created.json!['id'] as String;
    _marker = marker;
    _log.write(
      '  marker returned in create response: '
      '${_has(created.json!['description'])}',
    );
    await api.call(
      'POST',
      '/playlists/$_markerPlaylistId/items',
      template: 'POST /playlists/{id}/items (A1) (test h)',
      body: {
        'uris': [a1.uri],
      },
    );
    await _markerReads();
  }

  /// The two reads of test (h6). Logs only whether the marker came back
  /// and, for the list, whether the playlist was listed at all.
  Future<void> _markerReads() async {
    final id = _markerPlaylistId;
    if (id == null) throw ProbeException('Run marker-test first.');
    final one = await api.call(
      'GET',
      '/playlists/$id',
      template: 'GET /playlists/{id} (test h)',
    );
    if (one.ok) {
      _log.write(
        '  GET /playlists/{id}: marker returned: '
        '${_has(one.json?['description'])}',
      );
    }
    var listed = false;
    for (var page = 0; page < 5 && !listed; page++) {
      final list = await api.call(
        'GET',
        '/me/playlists',
        template: 'GET /me/playlists (limit 50, offset ${page * 50})',
        query: {'limit': '50', 'offset': '${page * 50}'},
      );
      if (!list.ok) return;
      final items = (list.json?['items'] as List? ?? [])
          .cast<Map<String, dynamic>?>();
      for (final playlist in items) {
        if (playlist?['id'] == id) {
          listed = true;
          _log.write(
            '  GET /me/playlists: listed: yes (page ${page + 1}), '
            'marker returned: ${_has(playlist?['description'])}',
          );
        }
      }
      if (list.json?['next'] == null) break;
    }
    if (!listed) _log.write('  GET /me/playlists: listed: no');
  }

  /// "yes" if [description] contains this run's marker. The description
  /// itself is never logged.
  String _has(Object? description) {
    final marker = _marker;
    if (description == null) return 'no (description null)';
    if (marker == null) return 'not checked (no marker yet)';
    return description is String && description.contains(marker)
        ? 'yes'
        : 'no (description present, marker missing)';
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
