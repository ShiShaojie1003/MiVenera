import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:uuid/uuid.dart';

/// OpenCode Go endpoint and request helpers.
///
/// The app stores the OpenAI-compatible base URL
/// (`https://opencode.ai/inference/go/openai/v1`). Users may also paste the
/// shorter official base or a complete `/chat/completions` URL; all accepted
/// forms resolve to the same sibling endpoints without duplicating suffixes.
class OpenCodeGoUrls {
  static const officialBaseUrl = 'https://opencode.ai/inference/go';

  static const officialOpenAiBaseUrl =
      'https://opencode.ai/inference/go/openai/v1';

  static const officialChatCompletionsUrl =
      '$officialOpenAiBaseUrl/chat/completions';

  static const officialModelsUrl = '$officialOpenAiBaseUrl/models';

  /// Whether [rawUrl] points at either the current OpenCode Go gateway
  /// (`/inference/go`) or the older `/zen/go` endpoint still saved by older
  /// versions of the app.
  static bool isOpenCodeGoUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || !uri.hasScheme) return false;
    final host = uri.host.toLowerCase();
    if (host != 'opencode.ai' && host != 'www.opencode.ai') return false;
    var path = uri.path.toLowerCase();
    while (path.length > 1 && path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    return path == '/inference/go' ||
        path.startsWith('/inference/go/') ||
        path == '/zen/go' ||
        path.startsWith('/zen/go/');
  }

  /// Normalizes [rawUrl] to an OpenAI-compatible base URL without a trailing
  /// slash or `/chat/completions` suffix.
  static String baseUrlOf(String rawUrl) {
    var url = rawUrl.trim();
    if (url.isEmpty) return '';
    var uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) {
      url = _stripTrailingSlashes(url);
      if (url.endsWith('/chat/completions')) {
        url = url.substring(0, url.length - '/chat/completions'.length);
      }
      return _stripTrailingSlashes(url);
    }
    var path = _stripTrailingSlashes(uri.path);
    if (path.endsWith('/chat/completions')) {
      path = path.substring(0, path.length - '/chat/completions'.length);
    }
    final host = uri.host.toLowerCase();
    if (host == 'opencode.ai' || host == 'www.opencode.ai') {
      if (path == '/inference/go' ||
          path == '/inference/go/openai' ||
          path == '/inference/go/v1') {
        path = '/inference/go/openai/v1';
      } else if (path == '/zen/go') {
        path = '/zen/go/v1';
      }
    }
    return uri.replace(path: _stripTrailingSlashes(path)).toString();
  }

  static String chatCompletionsUrlOf(String rawUrl) =>
      _appendPath(baseUrlOf(rawUrl), '/chat/completions');

  static String modelsUrlOf(String rawUrl) =>
      _appendPath(baseUrlOf(rawUrl), '/models');

  /// Removes credentials and query/fragment data so a URL can be shown in
  /// errors and logs without leaking an API key supplied as a query parameter.
  static String redact(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || !uri.hasScheme) return rawUrl.trim();
    // Rebuild the address instead of using query:null, which preserves the
    // existing query in package:core's Uri.replace implementation.
    return Uri(
      scheme: uri.scheme,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: uri.path,
    ).toString();
  }

  static String _appendPath(String base, String suffix) {
    if (base.isEmpty) return base;
    final uri = Uri.tryParse(base);
    if (uri == null || !uri.hasScheme) return '$base$suffix';
    return uri.replace(path: '${uri.path}$suffix').toString();
  }

  static String _stripTrailingSlashes(String value) {
    var result = value;
    while (result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }
}

/// Stable session IDs for OpenCode Go's `x-opencode-session` header.
///
/// One ID belongs to the app process; translation scopes (for example one
/// comic) receive their own ID the first time they are seen. Retries and later
/// pages in the same scope reuse it. IDs are generated lazily and never
/// rotated per HTTP request.
class OpenCodeGoSessionManager {
  static const _segment = 'ses_venerax_';
  static final _uuid = Uuid();
  static String _applicationSessionId = _newSessionId();
  static final Map<String, String> _scopedSessions = {};

  static String get applicationSessionId => _applicationSessionId;

  /// Generates the application session at app startup. Tests may call this
  /// before touching the translator.
  static void ensureApplicationSession() {
    if (_applicationSessionId.isEmpty) {
      _applicationSessionId = _newSessionId();
    }
  }

  /// Returns a stable ID for [scope], or the application session when no
  /// scope is supplied.
  static String sessionIdFor(String? scope) {
    final key = scope?.trim() ?? '';
    if (key.isEmpty) return _applicationSessionId;
    return _scopedSessions.putIfAbsent(key, () => _newSessionId(key));
  }

  @visibleForTesting
  static void resetForTesting() {
    _applicationSessionId = _newSessionId();
    _scopedSessions.clear();
  }

  /// Scoped sessions are derived from the scope so they stay stable across
  /// app restarts; only the process-wide fallback is random.
  static String _newSessionId([String? scope]) {
    final key = scope?.trim();
    if (key == null || key.isEmpty) return '$_segment${_uuid.v4()}';
    return '$_segment${_uuid.v5(Uuid.NAMESPACE_URL, 'venerami:$key')}';
  }
}

/// Headers sent to OpenCode Go model requests.
class OpenCodeGoHeaders {
  static const contentTypeJson = 'application/json';

  static String userAgent(String appVersion) =>
      'VeneraX/${appVersion.trim().isEmpty ? '0.0.0' : appVersion.trim()}';

  /// Defaults are applied first; [customHeaders] override them by header name
  /// (case-insensitively) while keeping the custom spelling.
  static Map<String, String> build({
    required String apiKey,
    required String appVersion,
    String? sessionId,
    Map<String, String> customHeaders = const {},
  }) {
    final headers = <String, String>{
      'Content-Type': contentTypeJson,
      'User-Agent': userAgent(appVersion),
      if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey',
      if (sessionId != null) 'x-opencode-session': sessionId,
    };
    return merge(defaults: headers, customHeaders: customHeaders);
  }

  static Map<String, String> merge({
    required Map<String, String> defaults,
    required Map<String, String> customHeaders,
  }) {
    final result = Map<String, String>.from(defaults);
    for (final entry in customHeaders.entries) {
      final name = entry.key.trim();
      if (name.isEmpty) continue;
      result.removeWhere((key, _) => key.toLowerCase() == name.toLowerCase());
      result[name] = entry.value;
    }
    return result;
  }
}

/// A short, user-readable error from OpenCode Go.
class LlmTranslationException implements Exception {
  const LlmTranslationException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// A 2xx response that contained no usable completion text. Kept distinct so
/// the translator can try the optional non-streaming fallback once.
class OpenCodeGoEmptyReplyException extends LlmTranslationException {
  const OpenCodeGoEmptyReplyException(super.message);
}

/// An explicit error object delivered inside an SSE/JSON payload.
class OpenCodeGoStreamErrorException extends LlmTranslationException {
  const OpenCodeGoStreamErrorException(super.message);
}

/// Formatting helpers for server-provided error bodies. Output is brief,
/// single-line and stripped of credentials before it reaches errors or logs.
class OpenCodeGoErrorFormatter {
  static String fromBody(
    Object? body, {
    required int statusCode,
    String apiKey = '',
  }) {
    Object? decoded = body;
    if (body is String) {
      final text = body.trim();
      if (text.isNotEmpty) {
        try {
          decoded = jsonDecode(text);
        } catch (_) {
          decoded = text;
        }
      }
    }
    return _format(
      decoded,
      fallback: _defaultReason(statusCode),
      apiKey: apiKey,
    );
  }

  static String fromJson(
    Object? payload, {
    String fallback = '',
    String apiKey = '',
  }) => _format(payload, fallback: fallback, apiKey: apiKey);

  static String sanitize(String text, {String apiKey = ''}) {
    var result = text;
    if (apiKey.isNotEmpty) {
      result = result.replaceAll(apiKey, '***');
    }
    result = result.replaceAll(
      RegExp(r'Bearer\s+[^\s,;]+', caseSensitive: false),
      'Bearer ***',
    );
    result = result.replaceAll(RegExp(r'(sk|ses)-[A-Za-z0-9_\-]{8,}'), '***');
    result = result.replaceAllMapped(
      RegExp(r'https?://[^\s)\]]+'),
      (match) => OpenCodeGoUrls.redact(match.group(0)!),
    );
    return result;
  }

  static String _format(
    Object? payload, {
    required String fallback,
    String apiKey = '',
  }) {
    String? summary;
    if (payload is Map) {
      final error = payload['error'];
      if (error is Map) {
        final message = error['message'];
        final type = error['type'] ?? error['code'];
        if (message is String && message.trim().isNotEmpty) {
          final cleanMessage = _oneLine(message);
          summary = type != null && type.toString().trim().isNotEmpty
              ? '${_oneLine(type.toString())}: $cleanMessage'
              : cleanMessage;
        } else {
          final nested = _format(error, fallback: '', apiKey: apiKey);
          if (nested.isNotEmpty) summary = nested;
        }
      } else if (error is String && error.trim().isNotEmpty) {
        summary = _oneLine(error);
      }
      summary ??= _stringField(payload['message']);
      summary ??= _stringField(payload['detail']);
      summary ??= _stringField(payload['msg']);
    } else if (payload is String) {
      summary = _oneLine(payload);
    }
    var result = (summary == null || summary.isEmpty) ? fallback : summary;
    result = sanitize(result, apiKey: apiKey);
    if (result.length > 400) {
      result = '${result.substring(0, 397)}...';
    }
    return result;
  }

  static String? _stringField(Object? value) {
    if (value is String && value.trim().isNotEmpty) return _oneLine(value);
    return null;
  }

  static String _oneLine(String value) =>
      value.replaceAll(RegExp(r'\s+'), ' ').trim();

  static String _defaultReason(int statusCode) {
    if (statusCode == 401) return 'API key is invalid or expired';
    if (statusCode == 403) {
      return 'Model access is not permitted or the request was blocked';
    }
    if (statusCode == 404) {
      return 'API URL, model or endpoint was not found';
    }
    if (statusCode == 429) return 'Rate limit or quota exceeded';
    if (statusCode >= 500) return 'Server temporarily unavailable';
    if (statusCode >= 400) return 'Request was rejected by the server';
    return 'Empty response body';
  }
}

/// Non-sensitive stream observations written to the image-translation log.
class LlmStreamDiagnostics {
  int dataEvents = 0;
  int malformedEvents = 0;
  int emptyChoiceEvents = 0;
  bool receivedContent = false;
}
