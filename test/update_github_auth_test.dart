import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/foundation/github_update.dart';
import 'package:venera/foundation/update_manifest.dart';
import 'package:venera/network/app_update_download.dart';

class _RecordedAdapter implements HttpClientAdapter {
  _RecordedAdapter(this._handle);

  final Future<ResponseBody> Function(RequestOptions options) _handle;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    return _handle(options);
  }

  @override
  void close({bool force = false}) {}
}

String? _header(RequestOptions options, String name) {
  for (final entry in options.headers.entries) {
    if (entry.key.toLowerCase() == name.toLowerCase()) {
      return entry.value?.toString();
    }
  }
  return null;
}

ResponseBody _jsonResponse(int status, Map<String, dynamic> body) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

Map<String, dynamic> _releaseJson({
  String tag = 'v3.1.4',
  List<String> assetNames = const ['MiVenera-v3.1.4-android-arm64-v8a.apk'],
}) {
  return {
    'tag_name': tag,
    'html_url': 'https://github.com/ShiShaojie1003/MiVenera/releases/tag/$tag',
    'assets': [
      for (var i = 0; i < assetNames.length; i++)
        {
          'name': assetNames[i],
          'url':
              'https://api.github.com/repos/ShiShaojie1003/MiVenera/releases/assets/${i + 1}',
          'browser_download_url':
              'https://github.com/ShiShaojie1003/MiVenera/releases/download/$tag/${assetNames[i]}',
          'size': 123,
          'digest': 'sha256:abcd',
        },
    ],
  };
}

void main() {
  const config = GitHubUpdateConfig(owner: 'ShiShaojie1003', repo: 'MiVenera');

  group('repository configuration', () {
    test('uses the private repository owner and latest-release URL', () {
      expect(config.owner, 'ShiShaojie1003');
      expect(config.repo, 'MiVenera');
      expect(
        config.latestReleaseUrl,
        'https://api.github.com/repos/ShiShaojie1003/MiVenera/releases/latest',
      );
    });
  });

  group('token resolution', () {
    test('trimmed setting wins over compile-time fallbacks', () {
      expect(
        resolveGithubAccessToken(
          settingsToken: '  ghp_setting  ',
          githubToken: ' ghp_github ',
          ghToken: 'ghp_gh',
        ),
        'ghp_setting',
      );
    });

    test('blank setting falls back to GITHUB_TOKEN then GH_TOKEN', () {
      expect(
        resolveGithubAccessToken(
          settingsToken: '   ',
          githubToken: ' ghp_github ',
          ghToken: 'ghp_gh',
        ),
        'ghp_github',
      );
      expect(
        resolveGithubAccessToken(
          settingsToken: '',
          githubToken: '   ',
          ghToken: ' ghp_gh ',
        ),
        'ghp_gh',
      );
      expect(
        resolveGithubAccessToken(
          settingsToken: null,
          githubToken: '',
          ghToken: '',
        ),
        '',
      );
    });

    test('non-string setting is ignored', () {
      expect(
        resolveGithubAccessToken(
          settingsToken: 42,
          githubToken: 'ghp_github',
          ghToken: '',
        ),
        'ghp_github',
      );
    });
  });

  group('API requests', () {
    test('sends auth and required GitHub API headers', () async {
      final adapter = _RecordedAdapter(
        (_) async => _jsonResponse(200, _releaseJson()),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      try {
        final release = await fetchLatestGithubRelease(
          dio,
          config,
          token: ' ghp_secret ',
        );
        expect(adapter.requests, hasLength(1));
        final request = adapter.requests.single;
        expect(
          request.uri.toString(),
          'https://api.github.com/repos/ShiShaojie1003/MiVenera/releases/latest',
        );
        expect(_header(request, 'accept'), 'application/vnd.github+json');
        expect(_header(request, 'x-github-api-version'), '2022-11-28');
        expect(_header(request, 'authorization'), 'Bearer ghp_secret');
        expect(release.version, '3.1.4');
        expect(release.tag, 'v3.1.4');
        expect(
          release.assets.single.name,
          'MiVenera-v3.1.4-android-arm64-v8a.apk',
        );
        expect(release.assets.single.apiUrl, contains('/releases/assets/1'));
        expect(release.assets.single.isApk, isTrue);
      } finally {
        dio.close(force: true);
      }
    });

    test('omits Authorization when no token is configured', () async {
      final adapter = _RecordedAdapter(
        (_) async => _jsonResponse(200, _releaseJson()),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      try {
        await fetchLatestGithubRelease(dio, config, token: '  ');
        final request = adapter.requests.single;
        expect(_header(request, 'authorization'), isNull);
        expect(_header(request, 'accept'), 'application/vnd.github+json');
        expect(_header(request, 'x-github-api-version'), '2022-11-28');
      } finally {
        dio.close(force: true);
      }
    });

    test('supports a plain JSON string response', () async {
      final adapter = _RecordedAdapter(
        (_) async => ResponseBody.fromString(
          jsonEncode(_releaseJson(tag: 'v3.2.0')),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        ),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      try {
        final release = await fetchLatestGithubRelease(dio, config, token: '');
        expect(release.version, '3.2.0');
      } finally {
        dio.close(force: true);
      }
    });
  });

  group('HTTP failure guidance', () {
    Future<Object> failureFor(int status, {required String token}) async {
      final adapter = _RecordedAdapter(
        (_) async => _jsonResponse(status, {'message': 'failure'}),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      try {
        await fetchLatestGithubRelease(dio, config, token: token);
        fail('expected an exception for HTTP $status');
      } catch (error) {
        return error;
      } finally {
        dio.close(force: true);
      }
    }

    test('unauthenticated 404 asks for a token in the UI settings', () async {
      final error = await failureFor(404, token: '');
      expect(error, isA<GitHubUpdateException>());
      final exception = error as GitHubUpdateException;
      expect(
        exception.failure,
        GitHubUpdateFailure.privateRepositoryTokenRequired,
      );
      expect(exception.statusCode, 404);
      expect(kGithubPrivateRepositoryMessage, contains('private'));
      expect(
        kGithubPrivateRepositoryMessage,
        contains('Settings → About & help → Version and updates'),
      );
    });

    test('401 and 403 without a token ask for a token', () async {
      for (final status in [401, 403]) {
        final error = await failureFor(status, token: '');
        expect(error, isA<GitHubUpdateException>());
        expect(
          (error as GitHubUpdateException).failure,
          GitHubUpdateFailure.privateRepositoryTokenRequired,
        );
      }
    });

    test(
      'rejected token reports authentication failure, not generic 404',
      () async {
        for (final status in [401, 403, 404]) {
          final error = await failureFor(status, token: 'ghp_invalid');
          expect(error, isA<GitHubUpdateException>());
          final exception = error as GitHubUpdateException;
          expect(exception.failure, GitHubUpdateFailure.authenticationFailed);
          expect(
            kGithubAuthenticationFailedMessage,
            contains('authentication'),
          );
        }
      },
    );

    test('5xx responses keep generic exception behavior', () async {
      final error = await failureFor(500, token: 'ghp_secret');
      expect(error, isA<Exception>());
      expect(error, isNot(isA<GitHubUpdateException>()));
      expect(error.toString(), contains('Failed to get release info'));
    });

    test('network errors surface as DioException', () async {
      final adapter = _RecordedAdapter(
        (options) async => throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionTimeout,
        ),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      try {
        await expectLater(
          fetchLatestGithubRelease(dio, config, token: 'ghp_secret'),
          throwsA(
            isA<DioException>().having(
              (e) => e.type,
              'type',
              DioExceptionType.connectionTimeout,
            ),
          ),
        );
      } finally {
        dio.close(force: true);
      }
    });
  });

  group('asset selection and release metadata', () {
    test('still selects the arm64 APK asset name', () {
      final names = [
        'MiVenera-v3.1.3-android-armeabi-v7a.apk',
        'MiVenera-v3.1.3-android-arm64-v8a.apk',
        'MiVenera-v3.1.3-android-x86_64.apk',
        'MiVenera-v3.1.3-windows.zip',
      ];
      expect(
        selectAndroidUpdateAssetName(names, ['arm64-v8a']),
        'MiVenera-v3.1.3-android-arm64-v8a.apk',
      );
    });

    test('parses assets and drops incomplete entries', () {
      final release = parseGithubRelease({
        'tag_name': 'v3.1.4',
        'html_url': 'https://example.invalid/release',
        'assets': [
          {
            'name': 'MiVenera-v3.1.4-android-arm64-v8a.apk',
            'url': 'https://api.github.com/assets/1',
            'browser_download_url':
                'https://github.com/ShiShaojie1003/MiVenera/releases/download/v3.1.4/app.apk',
            'size': 321,
            'digest': 'sha256:1234',
          },
          {'name': 'missing-urls.apk'},
          {'url': 'https://api.github.com/assets/2'},
          'not-a-map',
        ],
      });
      expect(release.version, '3.1.4');
      expect(release.htmlUrl, 'https://example.invalid/release');
      expect(release.assets, hasLength(1));
      expect(
        release.assets.single.name,
        'MiVenera-v3.1.4-android-arm64-v8a.apk',
      );
      expect(release.assets.single.size, 321);
      expect(release.assets.single.digest, 'sha256:1234');
      expect(release.assets.single.isApk, isTrue);
    });

    test('compares versions without suffix or leading v', () {
      expect(isGithubVersionNewer('v3.1.4', '3.1.3'), isTrue);
      expect(isGithubVersionNewer('v3.1.3', '3.1.3+277'), isFalse);
      expect(isGithubVersionNewer('v3.2.0-beta.1', '3.1.9'), isTrue);
      expect(normalizeGithubVersion('v3.1.3+277'), '3.1.3');
    });
  });

  group('download headers and redirects', () {
    test('adds auth only for GitHub hosts', () {
      final api = Uri.parse(
        'https://api.github.com/repos/a/b/releases/assets/1',
      );
      final web = Uri.parse(
        'https://github.com/a/b/releases/download/v1/app.apk',
      );
      final cdn = Uri.parse('https://objects.githubusercontent.com/signed?x=1');
      final other = Uri.parse('https://github.com.evil.example/app.apk');
      final insecure = Uri.parse('http://github.com/a/b/app.apk');

      for (final uri in [api, web]) {
        final headers = githubDownloadHeadersForUri(uri, token: 'ghp_secret');
        expect(headers['Accept'], 'application/octet-stream');
        expect(headers['Authorization'], 'Bearer ghp_secret');
        expect(headers['X-GitHub-Api-Version'], '2022-11-28');
      }
      for (final uri in [cdn, other, insecure]) {
        final headers = githubDownloadHeadersForUri(uri, token: 'ghp_secret');
        expect(headers['Accept'], 'application/octet-stream');
        expect(headers.containsKey('Authorization'), isFalse);
        expect(headers.containsKey('X-GitHub-Api-Version'), isFalse);
      }
    });

    test('downloads via asset API and strips auth on CDN redirect', () async {
      final directory = await Directory.systemTemp.createTemp(
        'github-update-auth-',
      );
      final destination = File('${directory.path}/app.apk');
      final adapter = _RecordedAdapter((options) async {
        if (options.uri.host == 'api.github.com') {
          return ResponseBody.fromString(
            '',
            302,
            headers: {
              'location': [
                'https://objects.githubusercontent.com/signed/app.apk?sig=abc',
              ],
            },
          );
        }
        return ResponseBody.fromBytes(
          [1, 2, 3, 4],
          200,
          headers: {
            'content-length': ['4'],
          },
        );
      });
      final dio = Dio()..httpClientAdapter = adapter;
      try {
        await downloadAppUpdate(
          dio: dio,
          url:
              'https://api.github.com/repos/ShiShaojie1003/MiVenera/releases/assets/7',
          destination: destination,
          cancelToken: CancelToken(),
          onProgress: (_, _) {},
          headersForUri: (uri) =>
              githubDownloadHeadersForUri(uri, token: 'ghp_secret'),
          expectedSize: 4,
        );
        expect(adapter.requests, hasLength(2));
        final apiRequest = adapter.requests[0];
        expect(_header(apiRequest, 'authorization'), 'Bearer ghp_secret');
        expect(_header(apiRequest, 'accept'), 'application/octet-stream');
        expect(_header(apiRequest, 'x-github-api-version'), '2022-11-28');
        final cdnRequest = adapter.requests[1];
        expect(cdnRequest.uri.host, 'objects.githubusercontent.com');
        expect(cdnRequest.uri.queryParameters['sig'], 'abc');
        expect(_header(cdnRequest, 'authorization'), isNull);
        expect(_header(cdnRequest, 'accept'), 'application/octet-stream');
        expect(await destination.readAsBytes(), [1, 2, 3, 4]);
      } finally {
        dio.close(force: true);
        await directory.delete(recursive: true);
      }
    });

    test('keeps auth when GitHub redirects to another GitHub host', () async {
      final directory = await Directory.systemTemp.createTemp(
        'github-update-same-host-',
      );
      final destination = File('${directory.path}/app.apk');
      final adapter = _RecordedAdapter((options) async {
        if (options.uri.path.endsWith('/assets/7')) {
          return ResponseBody.fromString(
            '',
            302,
            headers: {
              'location': [
                'https://github.com/ShiShaojie1003/MiVenera/releases/download/v3.1.4/app.apk',
              ],
            },
          );
        }
        return ResponseBody.fromBytes([5, 6], 200);
      });
      final dio = Dio()..httpClientAdapter = adapter;
      try {
        await downloadAppUpdate(
          dio: dio,
          url:
              'https://api.github.com/repos/ShiShaojie1003/MiVenera/releases/assets/7',
          destination: destination,
          cancelToken: CancelToken(),
          onProgress: (_, _) {},
          headersForUri: (uri) =>
              githubDownloadHeadersForUri(uri, token: 'ghp_secret'),
        );
        expect(adapter.requests, hasLength(2));
        expect(adapter.requests[1].uri.host, 'github.com');
        expect(
          _header(adapter.requests[1], 'authorization'),
          'Bearer ghp_secret',
        );
        expect(await destination.readAsBytes(), [5, 6]);
      } finally {
        dio.close(force: true);
        await directory.delete(recursive: true);
      }
    });

    test('stops after the configured redirect limit', () async {
      final directory = await Directory.systemTemp.createTemp(
        'github-update-redirect-limit-',
      );
      final destination = File('${directory.path}/app.apk');
      final adapter = _RecordedAdapter(
        (_) async => ResponseBody.fromString(
          '',
          302,
          headers: {
            'location': [
              'https://api.github.com/repos/ShiShaojie1003/MiVenera/releases/assets/7',
            ],
          },
        ),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      try {
        await expectLater(
          downloadAppUpdate(
            dio: dio,
            url:
                'https://api.github.com/repos/ShiShaojie1003/MiVenera/releases/assets/7',
            destination: destination,
            cancelToken: CancelToken(),
            onProgress: (_, _) {},
            headersForUri: (uri) =>
                githubDownloadHeadersForUri(uri, token: 'ghp_secret'),
            maxRedirects: 2,
          ),
          throwsA(isA<HttpException>()),
        );
        expect(adapter.requests, hasLength(3));
        expect(await destination.exists(), isFalse);
      } finally {
        dio.close(force: true);
        await directory.delete(recursive: true);
      }
    });

    test('rejects a redirect to plain HTTP', () async {
      final directory = await Directory.systemTemp.createTemp(
        'github-update-insecure-redirect-',
      );
      final destination = File('${directory.path}/app.apk');
      final adapter = _RecordedAdapter(
        (_) async => ResponseBody.fromString(
          '',
          302,
          headers: {
            'location': ['http://objects.githubusercontent.com/app.apk'],
          },
        ),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      try {
        await expectLater(
          downloadAppUpdate(
            dio: dio,
            url:
                'https://api.github.com/repos/ShiShaojie1003/MiVenera/releases/assets/7',
            destination: destination,
            cancelToken: CancelToken(),
            onProgress: (_, _) {},
            headersForUri: (uri) =>
                githubDownloadHeadersForUri(uri, token: 'ghp_secret'),
          ),
          throwsA(isA<HttpException>()),
        );
        expect(adapter.requests, hasLength(1));
      } finally {
        dio.close(force: true);
        await directory.delete(recursive: true);
      }
    });
  });
}
