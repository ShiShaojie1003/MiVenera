part of 'settings_page.dart';

/// GitHub repository this build belongs to. Single edit point for a fork: the
/// update check, the update package download, the changelog fetch and the
/// repository link all resolve through these. Left pointing upstream, a fork
/// would compare against upstream releases and offer the upstream build as its
/// own update.
const kUpdateRepoOwner = 'ShiShaojie1003';
const kUpdateRepoName = 'MiVenera';

class AboutSettings extends StatefulWidget {
  const AboutSettings({super.key, this.section});

  final String? section;

  @override
  State<AboutSettings> createState() => _AboutSettingsState();
}

class _AboutSettingsState extends State<AboutSettings> {
  bool isCheckingUpdate = false;

  String get _localGithubToken {
    final value = appdata.settings['githubAccessToken'];
    return value is String ? value.trim() : '';
  }

  bool get _hasBuildGithubToken => resolveGithubAccessToken().isNotEmpty;

  Future<void> _editGithubToken() async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) =>
          _GithubTokenDialog(hasLocalToken: _localGithubToken.isNotEmpty),
    );
    if (result == null) return;
    final previous = appdata.settings['githubAccessToken'];
    appdata.settings['githubAccessToken'] = result.trim();
    try {
      await appdata.saveData(false);
    } catch (e, s) {
      appdata.settings['githubAccessToken'] = previous;
      Log.error('Save GitHub token', e.toString(), s);
      if (mounted) {
        context.showMessage(message: 'Failed to save GitHub access token'.tl);
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _openSection(String section) async {
    await _pushSettingsRoute(context, () => AboutSettings(section: section));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final section =
        widget.section ??
        _settingsSectionForTitle(7, _SettingsJumpScope.targetOf(context));
    return _SettingsPageView(
      title: 'About & help',
      description: 'Version information, help and troubleshooting',
      category: 7,
      section: section,
      onOpenSection: _openSection,
      intro: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image(
                width: 64,
                height: 64,
                image: AssetImage(LauncherIconService.current.inAppLogoAsset),
                filterQuality: FilterQuality.medium,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'VeneraMi · ${App.version}',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    "VeneraMi is a free and open-source, multi-platform comic reader forked from Venera and maintained with enhancements over the original."
                        .tl,
                    style: TextStyle(
                      fontSize: 12,
                      color: context.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      sections: [
        _SettingsSection(
          title: 'Version and updates',
          common: true,
          children: [
            ListTile(
              title: Text("Check for updates".tl),
              trailing: Button.filled(
                isLoading: isCheckingUpdate,
                child: Text("Check".tl),
                onPressed: () {
                  setState(() => isCheckingUpdate = true);
                  checkUpdateUi().then((_) {
                    if (mounted) setState(() => isCheckingUpdate = false);
                  });
                },
              ).fixHeight(32),
            ),
            ListTile(
              title: Text('Changelog'.tl),
              subtitle: Text('View changes in this and previous versions'.tl),
              trailing: const Icon(Icons.history),
              onTap: () =>
                  context.to(() => ChangelogPage(version: App.version)),
            ),
            _SwitchSetting(
              title: "Check for updates on startup".tl,
              settingKey: "checkUpdateOnStart",
            ),
            ListTile(
              key: const ValueKey('github-access-token-setting'),
              title: Text('GitHub access token'.tl),
              subtitle: Text(
                _localGithubToken.isNotEmpty
                    ? 'Configured. Tap to replace or clear.'.tl
                    : (_hasBuildGithubToken
                          ? 'Configured through the build. Tap to set a local token.'
                                .tl
                          : 'Not configured. Required to check for updates in the private repository.'
                                .tl),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _editGithubToken,
            ),
          ],
        ),
        _SettingsSection(
          title: 'Help',
          common: true,
          children: [
            ListTile(
              title: Text("Guide".tl),
              subtitle: Text("How to use the main features".tl),
              trailing: const Icon(Icons.menu_book_outlined),
              onTap: () => GuidePage.open(context),
            ),
            ListTile(
              title: Text("User Agreement & Disclaimer".tl),
              trailing: const Icon(Icons.info_outline),
              onTap: () => showDisclaimerDialog(context),
            ),
          ],
        ),
        _SettingsSection(
          title: 'Diagnostics & debugging',
          common: true,
          children: [
            _SettingsLink(
              title: 'App logs',
              subtitle: 'Search, filter and export runtime logs',
              icon: Icons.receipt_long_outlined,
              onTap: () => context.to(() => const LogsPage()),
            ),
            _SettingsLink(
              title: 'Crashes & unexpected exits',
              subtitle: 'View recent reports or turn on detailed diagnostics',
              icon: Icons.bug_report_outlined,
              onTap: () => context.to(() => const CrashHistoryPage()),
            ),
            _SettingsLink(
              title: 'Export diagnostic report',
              subtitle: 'Preview a redacted report before sharing it',
              icon: Icons.ios_share_outlined,
              onTap: () => context.to(() => const DiagnosticsPage()),
            ),
            _SettingsLink(
              title: 'Debug',
              subtitle: 'Advanced tools for troubleshooting',
              icon: Icons.code,
              onTap: () => context.to(() => const DebugPage()),
            ),
          ],
        ),
      ],
    );
  }
}
// --- Data & Config ---

class _UpdateCheckResult {
  final bool hasUpdate;
  final GitHubReleaseInfo? release;
  final GitHubUpdateConfig config;
  const _UpdateCheckResult({
    required this.hasUpdate,
    required this.release,
    required this.config,
  });
}

GitHubUpdateConfig _readGithubUpdateConfig() {
  return const GitHubUpdateConfig(
    owner: kUpdateRepoOwner,
    repo: kUpdateRepoName,
  );
}

String _readGithubAccessToken() {
  return resolveGithubAccessToken(
    settingsToken: appdata.settings['githubAccessToken'],
  );
}

/// Dedicated client for GitHub update traffic: no cookie jar, cache, or log
/// interceptor, so an Authorization header can never end up in app logs.
Dio _createGithubUpdateDio() {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 15),
    ),
  );
  dio.httpClientAdapter = createIOAdapter();
  return dio;
}

// --- Fetch & Compare ---

Future<GitHubReleaseInfo> _fetchLatestRelease(GitHubUpdateConfig config) async {
  final dio = _createGithubUpdateDio();
  try {
    return await fetchLatestGithubRelease(
      dio,
      config,
      token: _readGithubAccessToken(),
    );
  } finally {
    dio.close(force: true);
  }
}

String _githubUpdateErrorMessage(GitHubUpdateFailure failure) {
  return switch (failure) {
    GitHubUpdateFailure.privateRepositoryTokenRequired =>
      kGithubPrivateRepositoryMessage.tl,
    GitHubUpdateFailure.authenticationFailed =>
      kGithubAuthenticationFailedMessage.tl,
  };
}

Future<_UpdateCheckResult> _checkUpdateDetails() async {
  var config = _readGithubUpdateConfig();
  var release = await _fetchLatestRelease(config);
  var hasUpdate = _compareVersion(release.version, App.version);
  return _UpdateCheckResult(
    hasUpdate: hasUpdate,
    release: release,
    config: config,
  );
}

/// Returns the release-notes language slug for the current app locale.
/// Chinese maps to `zh-CN`; everything else falls back to `en`.
String _changelogLangSlug() {
  return App.locale.languageCode == 'zh' ? 'zh-CN' : 'en';
}

/// Fetches the per-language changelog for [release], preserving its sections.
/// The notes live in the repo at
/// `release-notes/<tag>.<lang>.md` and are read through the authenticated
/// GitHub contents API, pinned to the release tag so the content always
/// matches that version (raw.githubusercontent.com requires its own auth and
/// is not used).
///
/// Falls back to the English file when the localized one is missing, and
/// returns an empty list when neither can be fetched.
Future<List<GuideBlock>> _fetchChangelog(
  GitHubUpdateConfig config,
  GitHubReleaseInfo release,
) async {
  final token = _readGithubAccessToken();
  final dio = _createGithubUpdateDio();
  try {
    Future<String?> fetch(String lang) async {
      try {
        final filePath = Uri(
          pathSegments: ['release-notes', '${release.tag}.$lang.md'],
        ).toString();
        final url =
            'https://api.github.com/repos/${config.owner}/${config.repo}'
            '/contents/$filePath?ref=${Uri.encodeQueryComponent(release.tag)}';
        final response = await dio.get<String>(
          url,
          options: Options(
            responseType: ResponseType.plain,
            headers: githubApiHeaders(
              token,
              accept: 'application/vnd.github.raw+json',
            ),
            validateStatus: (status) => status != null,
          ),
        );
        if (response.statusCode != 200) return null;
        final body = response.data ?? "";
        return body.trim().isEmpty ? null : body;
      } catch (_) {
        return null;
      }
    }

    final lang = _changelogLangSlug();
    var content = await fetch(lang);
    content ??= lang == 'en' ? null : await fetch('en');
    if (content == null) return const [];
    return parseAppChangelog(content);
  } finally {
    dio.close(force: true);
  }
}

Future<void> checkUpdateUi([
  bool showMessageIfNoUpdate = true,
  bool delay = false,
]) async {
  try {
    var value = await _checkUpdateDetails();
    if (value.hasUpdate && value.release != null) {
      if (delay) await Future.delayed(const Duration(seconds: 2));
      final release = value.release!;
      final changelog = await _fetchChangelog(value.config, release);
      final androidPackage = App.isAndroid
          ? await _androidUpdatePackage()
          : null;
      final asset = App.isWindows
          ? _selectWindowsAsset(release.assets)
          : (App.isAndroid
                ? _selectAndroidAsset(release.assets, androidPackage?.abis)
                : null);
      final delta = asset == null
          ? null
          : await _findUpdateDelta(release, asset, androidPackage);
      await showDialog<void>(
        context: App.rootContext,
        barrierColor: Theme.of(App.rootContext).brightness == Brightness.dark
            ? const Color(0x77070c16)
            : const Color(0x4a1c2941),
        builder: (context) {
          return AppUpdateDialog(
            currentVersion: App.version,
            latestVersion: release.version,
            changelog: changelog,
            restartsAfterInstall: App.isWindows,
            downloadSize: asset?.size ?? 0,
            deltaSize: delta?.delta.patchSize ?? 0,
            prepareDeltaUpdate: delta == null
                ? null
                : (cancelToken, onProgress, onPreparing) async {
                    final downloaded = await _downloadUpdateAsset(
                      value.config,
                      delta.asset,
                      cancelToken: cancelToken,
                      onProgress: onProgress,
                    );
                    try {
                      onPreparing();
                      final result = await prepareDeltaUpdate(
                        delta: delta.delta,
                        sourcePath: delta.sourcePath,
                        patch: File(downloaded.path),
                        workDirectory: downloaded.directory,
                        fullSize: asset!.size,
                        cancelToken: cancelToken,
                      );
                      return PreparedAppUpdate(
                        install: () => _installDownloadedUpdate(
                          release,
                          asset,
                          result.path,
                          allowWindowsScript: false,
                        ),
                        discard: () =>
                            _discardUpdateAttempt(downloaded.directory),
                      );
                    } catch (e, s) {
                      await _discardUpdateAttempt(downloaded.directory);
                      if (cancelToken.isCancelled) {
                        throw cancelToken.cancelError!;
                      }
                      Log.error('Incremental update', e.toString(), s);
                      throw const DeltaUpdateException();
                    }
                  },
            onReleasePage: () async {
              var opened = false;
              try {
                opened = await launchUrlString(release.htmlUrl);
              } catch (e, s) {
                Log.error('Open Update Release', e.toString(), s);
              }
              if (!opened) {
                App.rootContext.showMessage(
                  message: 'Failed to open release page'.tl,
                );
              }
            },
            prepareUpdate: asset == null
                ? null
                : (cancelToken, onProgress) async {
                    final downloaded = await _downloadUpdateAsset(
                      value.config,
                      asset,
                      cancelToken: cancelToken,
                      onProgress: onProgress,
                    );
                    final path = downloaded.path;
                    try {
                      if (cancelToken.isCancelled) {
                        throw cancelToken.cancelError!;
                      }
                      if (!await _verifyDigestIfNeeded(path, asset.digest)) {
                        throw StateError(
                          'Update package verification failed'.tl,
                        );
                      }
                      if (cancelToken.isCancelled) {
                        throw cancelToken.cancelError!;
                      }
                    } catch (_) {
                      await _discardUpdateAttempt(downloaded.directory);
                      rethrow;
                    }
                    return PreparedAppUpdate(
                      install: () =>
                          _installDownloadedUpdate(release, asset, path),
                      discard: () =>
                          _discardUpdateAttempt(downloaded.directory),
                    );
                  },
          );
        },
      );
    } else if (showMessageIfNoUpdate) {
      App.rootContext.showMessage(message: "No new version available".tl);
    }
  } on GitHubUpdateException catch (e, s) {
    if (showMessageIfNoUpdate) {
      App.rootContext.showMessage(
        message: _githubUpdateErrorMessage(e.failure),
      );
    }
    Log.error("Check Update", e.toString(), s);
  } catch (e, s) {
    if (showMessageIfNoUpdate) {
      App.rootContext.showMessage(message: "Failed to check for updates".tl);
    }
    Log.error("Check Update", e.toString(), s);
  }
}
// --- Platform dispatch ---

Future<void> _installDownloadedUpdate(
  GitHubReleaseInfo release,
  GitHubReleaseAsset asset,
  String filePath, {
  bool allowWindowsScript = true,
}) async {
  try {
    if (App.isWindows) {
      await _updateWindows(
        release,
        asset,
        filePath,
        allowScript: allowWindowsScript,
      );
    } else if (App.isAndroid) {
      await _updateAndroid(filePath);
    } else {
      await launchUrlString(release.htmlUrl);
    }
  } catch (e, s) {
    Log.error('Install Update', e.toString(), s);
    App.rootContext.showMessage(message: 'Failed to start update installer'.tl);
  }
}

// --- Android ---

Future<({String path, List<String> abis, bool split})?>
_androidUpdatePackage() async {
  try {
    final data = await const MethodChannel(
      'venera/method_channel',
    ).invokeMapMethod<String, dynamic>('getUpdatePackage');
    if (data == null || data['path'] is! String || data['abis'] is! List) {
      return null;
    }
    return (
      path: data['path'] as String,
      abis: (data['abis'] as List).whereType<String>().toList(),
      split: data['split'] != false,
    );
  } catch (_) {
    return null;
  }
}

Future<({UpdateDelta delta, GitHubReleaseAsset asset, String sourcePath})?>
_findUpdateDelta(
  GitHubReleaseInfo release,
  GitHubReleaseAsset full,
  ({String path, List<String> abis, bool split})? androidPackage,
) async {
  try {
    if (!App.isWindows && (androidPackage == null || androidPackage.split)) {
      return null;
    }
    if (App.isWindows &&
        !File(
          FilePath.join(
            File(Platform.resolvedExecutable).parent.path,
            _windowsUpdaterExeName,
          ),
        ).existsSync()) {
      return null;
    }
    final manifests = release.assets
        .where((a) => a.name == 'update-manifest.json')
        .toList();
    if (manifests.length != 1 ||
        manifests.single.size <= 0 ||
        manifests.single.size > 256 * 1024) {
      return null;
    }
    final asset = manifests.single;
    // Only read assets from this release; the JSON never supplies arbitrary URLs.
    final token = CancelToken();
    final timeout = Timer(const Duration(seconds: 10), () => token.cancel());
    late List<UpdateDelta> deltas;
    try {
      final metadata = await _downloadUpdateAsset(
        _readGithubUpdateConfig(),
        asset,
        cancelToken: token,
        onProgress: (_, _) {},
      );
      try {
        final bytes = await File(metadata.path).readAsBytes();
        if (bytes.length != asset.size ||
            asset.digest == null ||
            'sha256:${sha256.convert(bytes)}' != asset.digest) {
          return null;
        }
        deltas = UpdateDelta.parse(
          jsonDecode(utf8.decode(bytes)),
          release.version,
        );
      } finally {
        await _discardUpdateAttempt(metadata.directory);
      }
    } finally {
      timeout.cancel();
    }
    final architecture = App.isWindows
        ? (Abi.current() == Abi.windowsArm64 ? 'arm64' : 'x64')
        : [
                'arm64-v8a',
                'armeabi-v7a',
                'x86_64',
              ].where((abi) => full.name.endsWith('-$abi.apk')).firstOrNull ??
              'universal';
    final candidates =
        deltas
            .where(
              (d) => d.matchesTarget(
                installedVersion: App.version,
                targetPlatform: App.isWindows ? 'windows' : 'android',
                targetArchitecture: architecture,
                fullAssetName: full.name,
                fullSize: full.size,
                fullDigest: full.digest,
              ),
            )
            .toList()
          ..sort((a, b) => a.patchSize.compareTo(b.patchSize));
    for (final delta in candidates) {
      final patches = release.assets
          .where(
            (a) =>
                a.name == delta.patchAsset &&
                a.size == delta.patchSize &&
                a.digest == 'sha256:${delta.patchSha256}',
          )
          .toList();
      if (patches.length != 1) continue;
      if (App.isAndroid &&
          await updateFileDigest(File(androidPackage!.path)) !=
              delta.oldSha256) {
        continue;
      }
      return (
        delta: delta,
        asset: patches.single,
        sourcePath: App.isWindows
            ? File(Platform.resolvedExecutable).parent.path
            : androidPackage!.path,
      );
    }
  } catch (e, s) {
    Log.warning('Incremental update', 'Full package selected: $e\n$s');
  }
  return null;
}

Future<void> _updateAndroid(String filePath) async {
  var opened = await _installAndroidApk(filePath);
  if (!opened) {
    opened = await launchUrlString(Uri.file(filePath).toString());
  }
  if (!opened) {
    App.rootContext.showMessage(
      message: "Update package downloaded to $filePath",
    );
  }
}

Future<bool> _installAndroidApk(String filePath) async {
  if (!App.isAndroid) return false;
  const channel = MethodChannel("venera/method_channel");
  try {
    final installed = await channel.invokeMethod<bool>("installApk", {
      "path": filePath,
    });
    return installed == true;
  } catch (e, s) {
    Log.error("Android Update", e.toString(), s);
    return false;
  }
}

// --- Windows ---

const _windowsUpdaterExeName = "venera_updater.exe";

Future<void> _updateWindows(
  GitHubReleaseInfo release,
  GitHubReleaseAsset asset,
  String filePath, {
  bool allowScript = true,
}) async {
  if (asset.isExe) {
    await _runWindowsInstaller(filePath);
    return;
  }
  if (asset.isZip) {
    await _runWindowsZipUpdater(filePath, allowScript: allowScript);
    return;
  }
  await launchUrlString(release.htmlUrl);
}

// --- Download ---

Future<({String path, Directory directory})> _downloadUpdateAsset(
  GitHubUpdateConfig config,
  GitHubReleaseAsset asset, {
  required CancelToken cancelToken,
  required ProgressCallback onProgress,
}) async {
  var updatesDir = Directory(FilePath.join(App.cachePath, "updates"));
  if (!updatesDir.existsSync()) updatesDir.createSync(recursive: true);
  try {
    await removeStaleUpdateAttempts(updatesDir);
  } catch (e, s) {
    Log.error('Update cleanup', e.toString(), s);
  }
  // A canceled attempt may still be closing its stream when a retry starts.
  final attemptDir = await updatesDir.createTemp('download-');
  final destination = File(FilePath.join(attemptDir.path, asset.name));
  final token = _readGithubAccessToken();
  final dio = _createGithubUpdateDio();
  try {
    try {
      await downloadAppUpdate(
        dio: dio,
        // Private repositories only serve assets through the asset API URL.
        url: asset.apiUrl,
        destination: destination,
        cancelToken: cancelToken,
        onProgress: onProgress,
        headersForUri: (uri) => githubDownloadHeadersForUri(uri, token: token),
        expectedSize: asset.size,
      );
    } finally {
      dio.close(force: true);
    }
  } catch (e, s) {
    if (!cancelToken.isCancelled) {
      Log.error("Update Download", e.toString(), s);
    }
    await _discardUpdateAttempt(attemptDir);
    if (e is FileSystemException) {
      throw StateError(
        'Could not save the update. Check free space and folder access'.tl,
      );
    }
    if (e is DioException) {
      final failure = githubUpdateFailureForStatus(
        e.response?.statusCode ?? 0,
        hasToken: token.isNotEmpty,
      );
      if (failure != null) {
        throw StateError(_githubUpdateErrorMessage(failure));
      }
    }
    rethrow;
  }
  return (path: destination.path, directory: attemptDir);
}

Future<void> _discardUpdateAttempt(Directory directory) async {
  try {
    if (await directory.exists()) await directory.delete(recursive: true);
  } catch (e, s) {
    Log.error('Update cleanup', e.toString(), s);
  }
}

// --- Verification ---

Future<bool> _verifyDigestIfNeeded(String filePath, String? digestText) async {
  if (digestText == null || digestText.trim().isEmpty) return true;
  var digest = digestText.trim();
  if (!digest.toLowerCase().startsWith("sha256:")) return true;
  var expected = digest.substring("sha256:".length).trim().toLowerCase();
  if (expected.isEmpty) return true;
  var actual = await updateFileDigest(File(filePath));
  return actual == expected;
}
// --- Windows Installer ---

Future<void> _runWindowsInstaller(String installerPath) async {
  final exePath = Platform.resolvedExecutable;
  final scriptPath = FilePath.join(
    App.cachePath,
    "venera_windows_installer_updater.ps1",
  );
  await File(scriptPath).writeAsString(_buildWindowsInstallerUpdateScript());
  await _runWindowsUpdaterScript(
    scriptPath: scriptPath,
    args: ["-InstallerPath", installerPath, "-ExePath", exePath],
    message: "Installer started. App will close to continue update".tl,
  );
}

Future<void> _runWindowsZipUpdater(
  String zipPath, {
  bool allowScript = true,
}) async {
  var exePath = Platform.resolvedExecutable;
  var installDir = File(exePath).parent.path;

  if (await _runWindowsUpdaterExecutable(
    zipPath: zipPath,
    installDir: installDir,
    exePath: exePath,
  )) {
    return;
  }
  if (!allowScript) {
    throw StateError('Failed to start update installer'.tl);
  }
  App.rootContext.showMessage(
    message: "Failed to start updater, falling back to update script".tl,
  );

  var scriptPath = FilePath.join(App.cachePath, "venera_windows_updater.ps1");
  await File(scriptPath).writeAsString(_buildWindowsZipUpdateScript());
  await _runWindowsUpdaterScript(
    scriptPath: scriptPath,
    args: ["-ZipPath", zipPath, "-TargetDir", installDir, "-ExePath", exePath],
    message: "Update script started. App will restart after update".tl,
  );
}

Future<bool> _runWindowsUpdaterExecutable({
  required String zipPath,
  required String installDir,
  required String exePath,
}) async {
  final updaterPath = FilePath.join(installDir, _windowsUpdaterExeName);
  if (!File(updaterPath).existsSync()) return false;

  final updatesDir = Directory(FilePath.join(App.cachePath, "updates"));
  if (!updatesDir.existsSync()) updatesDir.createSync(recursive: true);

  final stagedUpdaterPath = FilePath.join(
    updatesDir.path,
    _windowsUpdaterExeName,
  );

  try {
    File(stagedUpdaterPath).deleteIfExistsSync();
    await File(updaterPath).copy(stagedUpdaterPath);
    await Process.start(
      stagedUpdaterPath,
      [
        "--app-dir",
        installDir,
        "--package-file",
        zipPath,
        "--app-exe",
        exePath,
        "--pid",
        pid.toString(),
        "--theme-colors",
        _windowsUpdaterThemeColors(),
        "--restart",
      ],
      mode: ProcessStartMode.detached,
      workingDirectory: updatesDir.path,
    );
    App.rootContext.showMessage(
      message: "Updater started. App will restart after update".tl,
    );
    await Future.delayed(const Duration(milliseconds: 400));
    SessionGuard.markCleanExit();
    exit(0);
  } catch (e, s) {
    Log.error("Windows Update", e.toString(), s);
    return false;
  }
}

String _windowsUpdaterThemeColors() {
  final colors = App.rootContext.colorScheme;
  final palette = {
    'primary': colors.primary,
    'onPrimary': colors.onPrimary,
    'primaryContainer': colors.primaryContainer,
    'onPrimaryContainer': colors.onPrimaryContainer,
    'surface': colors.surface,
    'surfaceContainerLow': colors.surfaceContainerLow,
    'onSurface': colors.onSurface,
    'onSurfaceVariant': colors.onSurfaceVariant,
    'outlineVariant': colors.outlineVariant,
    'error': colors.error,
  };
  return base64Url.encode(
    utf8.encode(
      jsonEncode(
        palette.map(
          (key, color) => MapEntry(
            key,
            '#${color.toARGB32().toRadixString(16).padLeft(8, '0')}',
          ),
        ),
      ),
    ),
  );
}

Future<void> _runWindowsUpdaterScript({
  required String scriptPath,
  required List<String> args,
  required String message,
}) async {
  await Process.start("powershell.exe", [
    "-NoProfile",
    "-NonInteractive",
    "-WindowStyle",
    "Hidden",
    "-ExecutionPolicy",
    "Bypass",
    "-File",
    scriptPath,
    ...args,
  ], mode: ProcessStartMode.detached);
  App.rootContext.showMessage(message: message);
  await Future.delayed(const Duration(milliseconds: 400));
  SessionGuard.markCleanExit();
  exit(0);
}
// --- PowerShell Scripts ---

String _buildWindowsInstallerUpdateScript() {
  return r'''
param(
  [Parameter(Mandatory=$true)][string]$InstallerPath,
  [Parameter(Mandatory=$true)][string]$ExePath
)
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
for ($i = 0; $i -lt 120; $i++) {
  try {
    $stream = [System.IO.File]::Open($ExePath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
    $stream.Close()
    break
  } catch { Start-Sleep -Milliseconds 500 }
}
try {
  $installerArgs = @('/VERYSILENT','/SUPPRESSMSGBOXES','/NOCANCEL','/SP-','/CLOSEAPPLICATIONS','/FORCECLOSEAPPLICATIONS','/NORESTART')
  Start-Process -FilePath $InstallerPath -ArgumentList $installerArgs -Wait | Out-Null
} catch {}
try { Start-Process -FilePath $ExePath | Out-Null } catch {}''';
}

String _buildWindowsZipUpdateScript() {
  return r'''
param(
  [Parameter(Mandatory=$true)][string]$ZipPath,
  [Parameter(Mandatory=$true)][string]$TargetDir,
  [Parameter(Mandatory=$true)][string]$ExePath
)
$ProgressPreference = "SilentlyContinue"
$logFile = Join-Path ([System.IO.Path]::GetDirectoryName($ZipPath)) "venera_update.log"
function Log($msg) {
  $ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
  "$ts  $msg" | Out-File -LiteralPath $logFile -Append -Encoding utf8
}
Log "Update started. ZipPath=$ZipPath TargetDir=$TargetDir ExePath=$ExePath"
$isAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltinRole]::Administrator)
$requiresElevation = $false
try {
  $probeFile = Join-Path $TargetDir ".venera_update_write_test"
  Set-Content -LiteralPath $probeFile -Value "test" -Encoding utf8
  Remove-Item -LiteralPath $probeFile -Force
} catch { $requiresElevation = $true }
Log "isAdmin=$isAdmin requiresElevation=$requiresElevation"
if ($requiresElevation -and -not $isAdmin) {
  try {
    $qp = { param($s) '"' + $s.Replace('"', '""') + '"' }
    $argString = "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File $(&$qp $PSCommandPath) -ZipPath $(&$qp $ZipPath) -TargetDir $(&$qp $TargetDir) -ExePath $(&$qp $ExePath)"
    Log "Elevating with args: $argString"
    Start-Process -FilePath "powershell.exe" -Verb RunAs -ArgumentList $argString -Wait
  } catch {
    Log "Elevation failed: $_"
    try { Start-Process -FilePath $ExePath } catch {}
  }
  exit
}
$extractDir = Join-Path ([System.IO.Path]::GetDirectoryName($ZipPath)) "venera_update_extract"
if (Test-Path -LiteralPath $extractDir) { Remove-Item -LiteralPath $extractDir -Recurse -Force }
New-Item -ItemType Directory -Path $extractDir | Out-Null
Log "Waiting for app to exit..."
$exited = $false
for ($i = 0; $i -lt 120; $i++) {
  try {
    $stream = [System.IO.File]::Open($ExePath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
    $stream.Close()
    $exited = $true
    break
  } catch { Start-Sleep -Milliseconds 500 }
}
if (-not $exited) { Log "WARNING: App exe still locked after 60s, attempting update anyway" }
Start-Sleep -Milliseconds 500
Log "Extracting zip..."
try {
  Expand-Archive -LiteralPath $ZipPath -DestinationPath $extractDir -Force
} catch {
  Log "Extract failed: $_"
  try { Start-Process -FilePath $ExePath | Out-Null } catch {}
  exit 1
}
$entries = Get-ChildItem -LiteralPath $extractDir
$sourceDir = $extractDir
if ($entries.Count -eq 1 -and $entries[0].PSIsContainer) { $sourceDir = $entries[0].FullName }
if (Test-Path -LiteralPath (Join-Path $sourceDir 'UserData')) {
  Log "Reserved UserData in update"
  Start-Process -FilePath $ExePath | Out-Null
  exit 1
}
Log "Source dir: $sourceDir (entries: $($entries.Count))"
Log "Copying files to $TargetDir ..."
$copyFailed = $false
try {
  Copy-Item -Path (Join-Path $sourceDir '*') -Destination $TargetDir -Recurse -Force -ErrorAction Stop
  Log "Copy succeeded"
} catch {
  Log "Copy-Item failed: $_"
  $copyFailed = $true
  Log "Retrying with robocopy..."
  try {
    $robocopyArgs = @($sourceDir, $TargetDir, '/E', '/NFL', '/NDL', '/NJH', '/NJS', '/NC', '/NS', '/NP', '/IS', '/IT')
    $rc = (Start-Process -FilePath "robocopy.exe" -ArgumentList $robocopyArgs -Wait -PassThru -NoNewWindow).ExitCode
    Log "Robocopy exit code: $rc"
    if ($rc -le 7) { $copyFailed = $false }
  } catch { Log "Robocopy also failed: $_" }
}
if ($copyFailed) { Log "Update FAILED - files not copied" } else { Log "Update completed successfully" }
try { Remove-Item -LiteralPath $extractDir -Recurse -Force -ErrorAction SilentlyContinue } catch {}
Log "Starting app..."
try { Start-Process -FilePath $ExePath } catch { Log "Failed to start app: $_" }''';
}
// --- Asset selection ---

GitHubReleaseAsset? _selectAndroidAsset(
  List<GitHubReleaseAsset> assets, [
  List<String>? abis,
]) {
  final name = selectAndroidUpdateAssetName(
    assets.map((a) => a.name).toList(),
    abis ?? [],
  );
  return assets.where((asset) => asset.name == name).firstOrNull;
}

GitHubReleaseAsset? _selectWindowsAsset(List<GitHubReleaseAsset> assets) {
  final windowsAssets = assets.where((asset) {
    var name = asset.lowerName;
    return name.contains("windows") || asset.isExe || asset.isZip;
  }).toList();
  final targetAssets = windowsAssets.isNotEmpty ? windowsAssets : assets;

  GitHubReleaseAsset? bestZip;
  var bestZipScore = 1 << 30;
  for (var asset in targetAssets) {
    if (!asset.isZip) continue;
    var name = asset.lowerName;
    var score = 100;
    if (name.contains("windows")) score -= 20;
    if (name.contains("portable")) score -= 10;
    if (isWindowsArm64 && name.contains("arm64")) score -= 30;
    if (!isWindowsArm64 && name.contains("arm64")) score += 50;
    if (score < bestZipScore) {
      bestZipScore = score;
      bestZip = asset;
    }
  }
  if (bestZip != null) return bestZip;

  GitHubReleaseAsset? bestInstaller;
  var bestInstallerScore = 1 << 30;
  for (var asset in targetAssets) {
    if (!asset.isExe) continue;
    var name = asset.lowerName;
    var score = 100;
    if (name.contains("installer") || name.contains("setup")) score -= 40;
    if (name.contains("windows")) score -= 20;
    if (name.contains("portable")) score += 20;
    if (score < bestInstallerScore) {
      bestInstallerScore = score;
      bestInstaller = asset;
    }
  }
  return bestInstaller;
}

// --- Version utilities ---

String _normalizeVersion(String version) {
  var result = version.trim();
  if (result.startsWith("v") || result.startsWith("V")) {
    result = result.substring(1);
  }
  result = result.split("+").first;
  result = result.split("-").first;
  return result;
}

/// return true if version1 > version2
bool _compareVersion(String version1, String version2) {
  var v1 = _normalizeVersion(version1).split(".");
  var v2 = _normalizeVersion(version2).split(".");
  final length = v1.length > v2.length ? v1.length : v2.length;
  for (var i = 0; i < length; i++) {
    final value1 = i < v1.length ? int.tryParse(v1[i]) ?? 0 : 0;
    final value2 = i < v2.length ? int.tryParse(v2[i]) ?? 0 : 0;
    if (value1 > value2) return true;
    if (value1 < value2) return false;
  }
  return false;
}

class _GithubTokenDialog extends StatefulWidget {
  const _GithubTokenDialog({required this.hasLocalToken});

  final bool hasLocalToken;

  @override
  State<_GithubTokenDialog> createState() => _GithubTokenDialogState();
}

class _GithubTokenDialogState extends State<_GithubTokenDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _trimmed => _controller.text.trim();

  @override
  Widget build(BuildContext context) {
    final canSave = _trimmed.isNotEmpty;
    return ContentDialog(
      title: 'GitHub access token'.tl,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Required to check for updates in the private repository. The token is stored only on this device and is never synced.'
                .tl,
          ),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('github-access-token-field'),
            controller: _controller,
            obscureText: _obscure,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText:
                  (widget.hasLocalToken
                          ? 'New GitHub access token'
                          : 'GitHub access token')
                      .tl,
              hintText: widget.hasLocalToken
                  ? 'Leave blank to keep the current token'.tl
                  : 'github_pat_…',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: (_obscure ? 'Show' : 'Hide').tl,
                icon: Icon(
                  _obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => ContentDialog.close(context),
          child: Text('Cancel'.tl),
        ),
        if (widget.hasLocalToken)
          OutlinedButton(
            key: const ValueKey('github-access-token-clear'),
            onPressed: () => ContentDialog.close(context, ''),
            child: Text('Clear token'.tl),
          ),
        FilledButton(
          key: const ValueKey('github-access-token-save'),
          onPressed: canSave
              ? () => ContentDialog.close(context, _trimmed)
              : null,
          child: Text('Save'.tl),
        ),
      ],
    );
  }
}
