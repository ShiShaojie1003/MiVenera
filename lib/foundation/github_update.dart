import 'dart:convert';

import 'package:dio/dio.dart';

/// Compile-time fallbacks for private update repositories. Empty when the build
/// did not define them; a runtime token saved in settings always wins.
const String kGithubTokenFromEnvironment = String.fromEnvironment(
  'GITHUB_TOKEN',
);
const String kGhTokenFromEnvironment = String.fromEnvironment('GH_TOKEN');

const String kGithubApiVersion = '2022-11-28';

/// Guidance shown when an unauthenticated request cannot see the private repo.
const String kGithubPrivateRepositoryMessage =
    'This repository is private. Add a GitHub access token in Settings → About & help → Version and updates to check for updates.';

/// Shown when a token was provided but GitHub still rejected it (401/403, or
/// the 404 GitHub returns for a private repo the token cannot access).
const String kGithubAuthenticationFailedMessage =
    'GitHub authentication failed. Check that your access token is valid and has access to this repository.';

enum GitHubUpdateFailure {
  privateRepositoryTokenRequired,
  authenticationFailed,
}

class GitHubUpdateException implements Exception {
  const GitHubUpdateException(this.failure, {this.statusCode});

  final GitHubUpdateFailure failure;
  final int? statusCode;

  @override
  String toString() =>
      'GitHubUpdateException(${failure.name}'
      '${statusCode == null ? '' : ', HTTP $statusCode'})';
}

/// Resolves the token without ever manufacturing or persisting one.
///
/// Precedence: saved setting (trimmed) > GITHUB_TOKEN > GH_TOKEN. Values that
/// are empty or whitespace-only are treated as absent.
String resolveGithubAccessToken({
  Object? settingsToken,
  String? githubToken = kGithubTokenFromEnvironment,
  String? ghToken = kGhTokenFromEnvironment,
}) {
  final fromSettings = settingsToken is String ? settingsToken.trim() : '';
  if (fromSettings.isNotEmpty) return fromSettings;
  final fromGithub = githubToken?.trim() ?? '';
  if (fromGithub.isNotEmpty) return fromGithub;
  return ghToken?.trim() ?? '';
}

class GitHubUpdateConfig {
  const GitHubUpdateConfig({
    required this.owner,
    required this.repo,
    this.apiBaseUrl = 'https://api.github.com',
  });

  final String owner;
  final String repo;
  final String apiBaseUrl;

  String get latestReleaseUrl {
    final base = apiBaseUrl.endsWith('/')
        ? apiBaseUrl.substring(0, apiBaseUrl.length - 1)
        : apiBaseUrl;
    return '$base/repos/$owner/$repo/releases/latest';
  }
}

class GitHubReleaseAsset {
  const GitHubReleaseAsset({
    required this.name,
    required this.apiUrl,
    required this.browserDownloadUrl,
    required this.size,
    this.digest,
  });

  final String name;
  final String apiUrl;
  final String browserDownloadUrl;
  final int size;
  final String? digest;

  String get lowerName => name.toLowerCase();
  bool get isApk => lowerName.endsWith('.apk');
  bool get isExe => lowerName.endsWith('.exe');
  bool get isZip => lowerName.endsWith('.zip');
}

class GitHubReleaseInfo {
  const GitHubReleaseInfo({
    required this.version,
    required this.tag,
    required this.htmlUrl,
    required this.assets,
  });

  final String version;
  final String tag;
  final String htmlUrl;
  final List<GitHubReleaseAsset> assets;
}

/// Headers for GitHub API and asset-API requests. The token is only added
/// when non-empty; callers must never log this map.
Map<String, String> githubApiHeaders(
  String token, {
  bool binary = false,
  String? accept,
}) {
  final accessToken = token.trim();
  return {
    'Accept':
        accept ??
        (binary ? 'application/octet-stream' : 'application/vnd.github+json'),
    'X-GitHub-Api-Version': kGithubApiVersion,
    if (accessToken.isNotEmpty) 'Authorization': 'Bearer $accessToken',
  };
}

/// Hosts that may receive the GitHub token. A redirect away from these hosts
/// (for example to the signed CDN URL for a release asset) must not receive it.
bool isGithubAuthHost(Uri uri) {
  if (uri.scheme != 'https') return false;
  final host = uri.host.toLowerCase();
  return host == 'api.github.com' ||
      host == 'github.com' ||
      host == 'www.github.com';
}

/// Per-request headers for an update download, recomputed for every redirect
/// target so an asset redirect never carries the Authorization header to the
/// signed CDN host.
Map<String, String> githubDownloadHeadersForUri(
  Uri uri, {
  required String token,
}) {
  final headers = <String, String>{'Accept': 'application/octet-stream'};
  if (isGithubAuthHost(uri)) {
    headers.addAll(githubApiHeaders(token, binary: true));
  }
  return headers;
}

/// Classifies an HTTP failure for presentation. Returns null for statuses that
/// should keep the generic network-error behavior (5xx, timeouts, etc.).
GitHubUpdateFailure? githubUpdateFailureForStatus(
  int statusCode, {
  required bool hasToken,
}) {
  if (statusCode == 401 || statusCode == 403 || statusCode == 404) {
    return hasToken
        ? GitHubUpdateFailure.authenticationFailed
        : GitHubUpdateFailure.privateRepositoryTokenRequired;
  }
  return null;
}

String normalizeGithubVersion(String version) {
  var result = version.trim();
  if (result.startsWith('v') || result.startsWith('V')) {
    result = result.substring(1);
  }
  result = result.split('+').first;
  result = result.split('-').first;
  return result;
}

/// Returns true when [version1] is newer than [version2].
bool isGithubVersionNewer(String version1, String version2) {
  final v1 = normalizeGithubVersion(version1).split('.');
  final v2 = normalizeGithubVersion(version2).split('.');
  final length = v1.length > v2.length ? v1.length : v2.length;
  for (var i = 0; i < length; i++) {
    final value1 = i < v1.length ? int.tryParse(v1[i]) ?? 0 : 0;
    final value2 = i < v2.length ? int.tryParse(v2[i]) ?? 0 : 0;
    if (value1 > value2) return true;
    if (value1 < value2) return false;
  }
  return false;
}

GitHubReleaseInfo parseGithubRelease(
  Map<String, dynamic> data, {
  String fallbackHtmlUrl = '',
}) {
  final tag = data['tag_name']?.toString() ?? '';
  final version = normalizeGithubVersion(tag);
  final htmlUrl = data['html_url']?.toString() ?? fallbackHtmlUrl;
  final assets = <GitHubReleaseAsset>[];
  if (data['assets'] is List) {
    for (final item in data['assets'] as List) {
      if (item is! Map) continue;
      final asset = Map<String, dynamic>.from(item);
      final name = asset['name']?.toString();
      final apiUrl = asset['url']?.toString();
      final browserUrl = asset['browser_download_url']?.toString();
      if (name == null ||
          name.isEmpty ||
          apiUrl == null ||
          apiUrl.isEmpty ||
          browserUrl == null ||
          browserUrl.isEmpty) {
        continue;
      }
      assets.add(
        GitHubReleaseAsset(
          name: name,
          apiUrl: apiUrl,
          browserDownloadUrl: browserUrl,
          size: (asset['size'] as num?)?.toInt() ?? 0,
          digest: asset['digest']?.toString(),
        ),
      );
    }
  }
  return GitHubReleaseInfo(
    version: version,
    tag: tag,
    htmlUrl: htmlUrl,
    assets: assets,
  );
}

/// Fetches the latest release from GitHub. Auth, missing-auth and 5xx failures
/// are surfaced as typed guidance or generic exceptions rather than a 404.
Future<GitHubReleaseInfo> fetchLatestGithubRelease(
  Dio dio,
  GitHubUpdateConfig config, {
  required String token,
}) async {
  final accessToken = token.trim();
  final response = await dio.get<dynamic>(
    config.latestReleaseUrl,
    options: Options(
      headers: githubApiHeaders(accessToken),
      validateStatus: (status) => status != null,
    ),
  );
  final statusCode = response.statusCode;
  if (statusCode != 200) {
    final failure = githubUpdateFailureForStatus(
      statusCode ?? 0,
      hasToken: accessToken.isNotEmpty,
    );
    if (failure != null) {
      throw GitHubUpdateException(failure, statusCode: statusCode);
    }
    throw Exception('Failed to get release info from GitHub');
  }
  var data = response.data;
  if (data is String) data = jsonDecode(data);
  if (data is! Map) throw Exception('Invalid release response');
  return parseGithubRelease(
    Map<String, dynamic>.from(data),
    fallbackHtmlUrl:
        'https://github.com/${config.owner}/${config.repo}/releases',
  );
}
