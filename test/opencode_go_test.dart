import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/image_translation/llm_translator.dart';
import 'package:venera/foundation/image_translation/opencode_go.dart';
import 'package:venera/foundation/log.dart';
import 'package:venera/utils/translations.dart';

const _secret = 'sk-opencode-secret-123456';

String _translation([String text = '你好']) => jsonEncode({
  'lines': [
    {'id': 0, 'text': text},
  ],
  'names': {},
});

String _sse(Object? payload) => 'data: ${jsonEncode(payload)}\n\n';

String _sseContent([String? content = '你好']) => _sse({
  'choices': [
    {
      'delta': {'content': content == null ? null : _translation(content)},
    },
  ],
});

String _jsonValid([String? content = '你好']) => jsonEncode({
  'choices': [
    {
      'message': {'content': content == null ? null : _translation(content)},
    },
  ],
});

class _ScriptedAdapter implements HttpClientAdapter {
  _ScriptedAdapter(this.respond);

  final ResponseBody Function(RequestOptions request, int index) respond;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return respond(options, requests.length - 1);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _body(
  String body,
  int status, {
  String contentType = 'application/json',
  Map<String, String> headers = const {},
}) => ResponseBody.fromString(
  body,
  status,
  headers: {
    Headers.contentTypeHeader: [contentType],
    for (final entry in headers.entries) entry.key: [entry.value],
  },
);

ResponseBody _streamBody(
  List<String> chunks,
  int status, {
  String contentType = 'text/event-stream',
}) => ResponseBody(
  Stream.fromIterable([
    for (final chunk in chunks) Uint8List.fromList(utf8.encode(chunk)),
  ]),
  status,
  headers: {
    Headers.contentTypeHeader: [contentType],
  },
);

String? _header(RequestOptions request, String name) {
  String? value;
  for (final entry in request.headers.entries) {
    if (entry.key.toLowerCase() == name.toLowerCase()) {
      value = entry.value.toString();
    }
  }
  return value;
}

Iterable<String> _headerNames(RequestOptions request) =>
    request.headers.keys.map((key) => key.toLowerCase());

void _useProvider({
  String url = OpenCodeGoUrls.officialOpenAiBaseUrl,
  String key = _secret,
  String model = 'glm-5',
  Map<String, String>? headers,
}) {
  appdata.settings['imageTranslationProviders'] = [
    {
      'id': 'fixture',
      'name': 'fixture',
      'url': url,
      'key': key,
      'model': model,
      'kind': 'openai',
      if (headers != null) 'advancedEnabled': true,
      if (headers != null) 'headers': headers,
    },
  ];
  appdata.settings['imageTranslationActiveProviderId'] = 'fixture';
}

Dio _dio(_ScriptedAdapter adapter) => Dio()..httpClientAdapter = adapter;

Future<LlmTranslationResult> _translate(
  _ScriptedAdapter adapter, {
  String scope = 'comic:fixture',
}) async {
  final client = _dio(adapter);
  addTearDown(client.close);
  return LlmTranslator.translateBatch(
    ['Hello'],
    'zh',
    sessionKey: scope,
    client: client,
  );
}

Future<Object?> _translationError(
  _ScriptedAdapter adapter, {
  String scope = 'comic:fixture',
}) async {
  try {
    await _translate(adapter, scope: scope);
  } catch (error) {
    return error;
  }
  return null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(AppTranslation.init);

  setUp(() {
    OpenCodeGoSessionManager.resetForTesting();
    appdata.settings['imageTranslationProviders'] = <dynamic>[];
    appdata.settings['imageTranslationActiveProviderId'] = '';
  });

  group('OpenCode Go URL normalization', () {
    test('accepts official base, OpenAI base and full chat URL', () {
      const expectedBase = 'https://opencode.ai/inference/go/openai/v1';
      for (final input in [
        'https://opencode.ai/inference/go',
        'https://opencode.ai/inference/go/',
        'https://opencode.ai/inference/go/openai',
        'https://opencode.ai/inference/go/openai/v1',
        'https://opencode.ai/inference/go/openai/v1/',
        'https://opencode.ai/inference/go/openai/v1/chat/completions',
        'https://opencode.ai/inference/go/openai/v1/chat/completions/',
      ]) {
        expect(OpenCodeGoUrls.baseUrlOf(input), expectedBase, reason: input);
        expect(
          OpenCodeGoUrls.chatCompletionsUrlOf(input),
          '$expectedBase/chat/completions',
          reason: input,
        );
        expect(OpenCodeGoUrls.modelsUrlOf(input), '$expectedBase/models');
      }
    });

    test('preserves custom OpenAI-compatible URLs without duplicates', () {
      expect(
        OpenCodeGoUrls.chatCompletionsUrlOf(
          'https://example.com/v1/chat/completions',
        ),
        'https://example.com/v1/chat/completions',
      );
      expect(
        OpenCodeGoUrls.modelsUrlOf('https://example.com/v1/'),
        'https://example.com/v1/models',
      );
      expect(
        OpenCodeGoUrls.baseUrlOf('http://127.0.0.1:8080/v1'),
        'http://127.0.0.1:8080/v1',
      );
      expect(OpenCodeGoUrls.modelsUrlOf(''), '');
    });

    test('redacts user info, query and fragment from displayed URLs', () {
      final redacted = OpenCodeGoUrls.redact(
        'https://user:pass@opencode.ai/inference/go/openai/v1?key=$_secret#frag',
      );
      expect(redacted, 'https://opencode.ai/inference/go/openai/v1');
      expect(redacted, isNot(contains('pass')));
      expect(redacted, isNot(contains(_secret)));
    });
  });

  test('recognises OpenCode Go endpoints without matching lookalikes', () {
    for (final url in [
      'https://opencode.ai/inference/go',
      'https://opencode.ai/inference/go/openai/v1',
      'https://www.opencode.ai/zen/go/v1/',
    ]) {
      expect(OpenCodeGoUrls.isOpenCodeGoUrl(url), isTrue, reason: url);
    }
    for (final url in [
      'https://opencode.ai.evil.test/inference/go',
      'https://example.test/inference/go/v1',
      'https://opencode.ai/',
    ]) {
      expect(OpenCodeGoUrls.isOpenCodeGoUrl(url), isFalse, reason: url);
    }
  });

  group('OpenCode Go provider configuration', () {
    test('migrates legacy /zen/go entries without changing their URL', () {
      final legacy = LlmProvider.fromJson({
        'id': 'legacy',
        'name': 'Legacy',
        'url': 'https://opencode.ai/zen/go/v1',
        'key': _secret,
        'model': 'glm-5',
        'kind': 'openai',
      })!;
      expect(legacy.kind, LlmProviderKind.opencodeGo);
      expect(legacy.isOpencodeGo, isTrue);
      expect(legacy.url, 'https://opencode.ai/zen/go/v1');
      expect(legacy.toJson()['kind'], 'opencode_go');
      expect(
        OpenCodeGoUrls.chatCompletionsUrlOf(legacy.url),
        'https://opencode.ai/zen/go/v1/chat/completions',
      );
    });

    test('keeps ordinary OpenAI-compatible providers unchanged', () {
      final ordinary = LlmProvider.fromJson({
        'id': 'gateway',
        'name': 'Gateway',
        'url': 'https://gateway.example/v1',
        'key': 'sk-fixture',
        'model': 'model',
        'kind': 'openai',
      })!;
      expect(ordinary.kind, LlmProviderKind.openai);
      expect(ordinary.isOpencodeGo, isFalse);
    });
  });

  group('OpenCode Go request headers', () {
    test('builds the versioned defaults', () {
      final headers = OpenCodeGoHeaders.build(
        apiKey: _secret,
        appVersion: '3.0.8',
        sessionId: 'ses_fixture',
      );
      expect(headers['Content-Type'], 'application/json');
      expect(headers['User-Agent'], 'VeneraX/3.0.8');
      expect(headers['Authorization'], 'Bearer $_secret');
      expect(headers['x-opencode-session'], 'ses_fixture');
    });

    test(
      'omits blank credentials and sessions, and uses a safe UA fallback',
      () {
        final headers = OpenCodeGoHeaders.build(apiKey: '', appVersion: ' ');
        expect(headers.containsKey('Authorization'), isFalse);
        expect(headers.containsKey('x-opencode-session'), isFalse);
        expect(headers['User-Agent'], 'VeneraX/0.0.0');
      },
    );

    test('custom headers override defaults case-insensitively', () {
      final headers = OpenCodeGoHeaders.build(
        apiKey: _secret,
        appVersion: '3.0.8',
        sessionId: 'default',
        customHeaders: {
          'authorization': 'Custom abc',
          'x-opencode-session': 'custom-session',
          'X-Trace': '42',
        },
      );
      expect(
        headers.entries
            .where((entry) => entry.key.toLowerCase() == 'authorization')
            .single
            .value,
        'Custom abc',
      );
      expect(headers['authorization'], 'Custom abc');
      expect(headers.containsKey('Authorization'), isFalse);
      expect(headers.containsKey('x-opencode-session'), isTrue);
      expect(headers['x-opencode-session'], 'custom-session');
      expect(headers['X-Trace'], '42');
    });
  });

  group('OpenCode Go sessions', () {
    test('scopes are stable, independent and default to the app session', () {
      final app = OpenCodeGoSessionManager.sessionIdFor(null);
      expect(OpenCodeGoSessionManager.sessionIdFor(''), app);
      expect(OpenCodeGoSessionManager.sessionIdFor('  '), app);
      final first = OpenCodeGoSessionManager.sessionIdFor('comic:one');
      expect(first, isNot(app));
      expect(OpenCodeGoSessionManager.sessionIdFor('comic:one'), first);
      expect(OpenCodeGoSessionManager.sessionIdFor('comic:two'), isNot(first));
      expect(first, startsWith('ses_venerax_'));
    });
  });

  group('OpenCode Go streaming completion', () {
    test(
      'collects split SSE content while skipping reasoning and usage',
      () async {
        final events =
            '${_sseContent().split('你好').first}你好'
            '${_sseContent().split('你好').last}'
            ': keep-alive\n\n'
            'data: {"choices":[{"delta":{"reasoning_content":"thinking"}}]}\n\n'
            'data: {"choices":[],"usage":{"total_tokens":3}}\n\n'
            'data: [DONE]\n\n';
        // Split in the middle of a data line to exercise chunk reassembly.
        final splitAt = events.indexOf('你好') + 1;
        _useProvider();
        final adapter = _ScriptedAdapter(
          (_, _) => _streamBody([
            events.substring(0, splitAt),
            events.substring(splitAt),
          ], 200),
        );
        final result = await _translate(adapter);
        expect(result.texts, ['你好']);
        expect(adapter.requests, hasLength(1));
        final request = adapter.requests.single;
        expect(request.method, 'POST');
        expect(
          request.uri.toString(),
          'https://opencode.ai/inference/go/openai/v1/chat/completions',
        );
        expect(_header(request, 'content-type'), 'application/json');
        expect(_header(request, 'authorization'), 'Bearer $_secret');
        expect(_header(request, 'user-agent'), startsWith('VeneraX/'));
        expect(
          _header(request, 'x-opencode-session'),
          OpenCodeGoSessionManager.sessionIdFor('comic:fixture'),
        );
        final data = request.data as Map;
        expect(data.keys.toSet(), {'model', 'stream', 'messages'});
        expect(data['model'], 'glm-5');
        expect(data['stream'], isTrue);
        expect(
          (data['messages'] as List).map((message) => message['role']).toList(),
          ['system', 'user'],
        );
      },
    );

    test('safely ignores null, missing and empty choices in SSE', () async {
      for (final event in [
        'data: {"choices":null}\n\n',
        'data: {"choices":[]}\n\n',
        'data: {}\n\n',
        'data: {"choices":[null]}\n\n',
        'data: {"choices":[{"delta":null}]}\n\n',
        'data: {"choices":[{"delta":{"content":null}}]}\n\n',
        'data: {"choices":[{"delta":{"content":["not","text"]}}]}\n\n',
      ]) {
        final text = await LlmTranslator.readCompletion(
          Stream.fromIterable([
            utf8.encode(event),
            utf8.encode(_sseContent()),
            utf8.encode('data: [DONE]\n\n'),
          ]),
          isEventStream: true,
          maxContentChars: 1000,
        );
        expect(text, _translation(), reason: event);
      }
    });

    test('reports an empty SSE completion with a readable error', () async {
      await expectLater(
        LlmTranslator.readCompletion(
          Stream.fromIterable([
            utf8.encode(': keep-alive\n\n'),
            utf8.encode('data: {"choices":[]}\n\n'),
            utf8.encode('data: [DONE]\n\n'),
          ]),
          isEventStream: true,
          maxContentChars: 1000,
        ),
        throwsA(
          isA<LlmTranslationException>().having(
            (error) => error.toString(),
            'message',
            'OpenCode Go returned an empty streamed completion',
          ),
        ),
      );
    });

    test('keeps reasoning_content out of plain JSON data', () async {
      final body = jsonEncode({
        'choices': [
          {
            'message': {
              'reasoning_content': 'internal reasoning',
              'content': _translation(),
            },
          },
        ],
      });
      final text = await LlmTranslator.readCompletion(
        Stream.value(utf8.encode(body)),
        isEventStream: false,
        maxContentChars: 1000,
      );
      expect(text, _translation());
    });

    test(
      'every invalid streaming content shape is empty, never RangeError',
      () async {
        for (final event in [
          'data: {"choices":null}\n\n',
          'data: {"choices":[]}\n\n',
          'data: {}\n\n',
          'data: {"choices":[{}]}\n\n',
          'data: {"choices":[{"delta":{}}]}\n\n',
          'data: {"choices":[{"delta":{"content":"   "}}]}\n\n',
          'data: not-json\n\n',
          'data: 7\n\n',
        ]) {
          String? content;
          Object? error;
          try {
            content = await LlmTranslator.readCompletion(
              Stream.fromIterable([
                utf8.encode(event),
                utf8.encode('data: [DONE]\n\n'),
              ]),
              isEventStream: true,
              maxContentChars: 1000,
            );
          } catch (e) {
            error = e;
          }
          expect(error, isNot(isA<RangeError>()), reason: event);
          if (error == null) {
            expect(content, isNotEmpty, reason: event);
          }
        }
      },
    );

    test(
      'malformed JSON response and choices shapes are readable errors',
      () async {
        for (final body in [
          'not-json',
          '[]',
          '{"choices":null}',
          '{"choices":[]}',
        ]) {
          Object? error;
          try {
            await LlmTranslator.readCompletion(
              Stream.value(utf8.encode(body)),
              isEventStream: false,
              maxContentChars: 1000,
            );
          } catch (e) {
            error = e;
          }
          expect(error, isA<LlmTranslationException>(), reason: body);
          expect(error, isNot(isA<RangeError>()), reason: body);
          expect(error.toString(), contains('OpenCode Go'), reason: body);
        }
      },
    );
  });

  group('OpenCode Go HTTP and fallback', () {
    test(
      'ordinary OpenAI-compatible requests get no OpenCode headers',
      () async {
        _useProvider(
          url: 'https://gateway.example/v1',
          headers: {'X-Trace': '42'},
        );
        final adapter = _ScriptedAdapter((_, _) => _body(_jsonValid(), 200));
        await _translate(adapter);
        expect(adapter.requests, hasLength(1));
        final request = adapter.requests.single;
        expect(
          request.uri.toString(),
          'https://gateway.example/v1/chat/completions',
        );
        expect(_headerNames(request), isNot(contains('x-opencode-session')));
        expect(_header(request, 'user-agent'), isNot(startsWith('VeneraX/')));
        expect(_header(request, 'x-trace'), '42');
        expect(_header(request, 'authorization'), 'Bearer $_secret');
      },
    );

    test('sends exactly one streamed request for an SSE success', () async {
      _useProvider();
      final adapter = _ScriptedAdapter(
        (_, _) => _streamBody([_sseContent(), 'data: [DONE]\n\n'], 200),
      );
      final result = await _translate(adapter);
      expect(result.texts, ['你好']);
      expect(adapter.requests, hasLength(1));
      expect((adapter.requests.single.data as Map)['stream'], isTrue);
    });

    test('parses a successful non-SSE JSON response', () async {
      _useProvider();
      final adapter = _ScriptedAdapter((_, _) => _body(_jsonValid(), 200));
      final result = await _translate(adapter);
      expect(result.texts, ['你好']);
      expect(adapter.requests, hasLength(1));
      expect((adapter.requests.single.data as Map)['stream'], isTrue);
    });

    test(
      'falls back once to stream=false after an empty streamed reply',
      () async {
        _useProvider();
        final adapter = _ScriptedAdapter((request, index) {
          if (index == 0) {
            return _streamBody([
              ': keep-alive\n\n',
              'data: {"choices":[]}\n\n',
              'data: [DONE]\n\n',
            ], 200);
          }
          return _body(_jsonValid(), 200);
        });
        final result = await _translate(adapter);
        expect(result.texts, ['你好']);
        expect(adapter.requests, hasLength(2));
        expect((adapter.requests[0].data as Map)['stream'], isTrue);
        expect((adapter.requests[1].data as Map)['stream'], isFalse);
        expect(
          _header(adapter.requests[0], 'x-opencode-session'),
          _header(adapter.requests[1], 'x-opencode-session'),
        );
        expect(
          adapter.requests[1].uri.toString(),
          'https://opencode.ai/inference/go/openai/v1/chat/completions',
        );
      },
    );

    test('falls back after a stream containing only [DONE]', () async {
      _useProvider();
      final adapter = _ScriptedAdapter((request, index) {
        if (index == 0) {
          return _streamBody(['data: [DONE]\n\n'], 200);
        }
        return _body(_jsonValid(), 200);
      });
      final result = await _translate(adapter);
      expect(result.texts, ['你好']);
      expect(adapter.requests, hasLength(2));
      expect((adapter.requests[1].data as Map)['stream'], isFalse);
    });

    test(
      'stops after the single non-stream fallback and reports details',
      () async {
        _useProvider();
        final adapter = _ScriptedAdapter(
          (_, _) => _body(jsonEncode({'choices': []}), 200),
        );
        final error = await _translationError(adapter);
        expect(error, isA<LlmTranslationException>());
        final message = (error as LlmTranslationException).message;
        expect(adapter.requests, hasLength(2));
        expect((adapter.requests[0].data as Map)['stream'], isTrue);
        expect((adapter.requests[1].data as Map)['stream'], isFalse);
        expect(message, startsWith('OpenCode Go HTTP 200:'));
        expect(
          message,
          contains('OpenCode Go returned an empty choices array'),
        );
        expect(message, contains('model: glm-5'));
        expect(
          message,
          contains(
            'url: https://opencode.ai/inference/go/openai/v1/chat/completions',
          ),
        );
        expect(message, contains('stage: non-stream-fallback'));
      },
    );

    test(
      'does not fall back when a stream reports an explicit server error',
      () async {
        _useProvider();
        final adapter = _ScriptedAdapter(
          (_, _) => _streamBody([
            _sse({
              'error': {
                'message': 'bad key $_secret',
                'type': 'invalid_request',
              },
            }),
            'data: [DONE]\n\n',
          ], 200),
        );
        final error = await _translationError(adapter);
        expect(adapter.requests, hasLength(1));
        expect(error, isA<LlmTranslationException>());
        final message = (error as LlmTranslationException).message;
        expect(message, startsWith('OpenCode Go HTTP 200:'));
        expect(message, contains('OpenCode Go stream error'));
        expect(message, contains('invalid_request'));
        expect(message, isNot(contains(_secret)));
        expect(message, contains('model: glm-5'));
        expect(message, contains('stage: stream'));
      },
    );

    test('401 is readable, sanitized and is not retried', () async {
      _useProvider();
      final adapter = _ScriptedAdapter(
        (_, _) => _body(
          jsonEncode({
            'error': {
              'message': 'Invalid API key $_secret; Bearer abcdef123456',
              'type': 'authentication_error',
            },
          }),
          401,
        ),
      );
      final error = await _translationError(adapter);
      expect(adapter.requests, hasLength(1));
      expect(error, isA<LlmTranslationException>());
      final message = (error as LlmTranslationException).message;
      expect(message, startsWith('OpenCode Go HTTP 401:'));
      expect(message, contains('authentication_error'));
      expect(message, contains('model: glm-5'));
      expect(
        message,
        contains(
          'url: https://opencode.ai/inference/go/openai/v1/chat/completions',
        ),
      );
      expect(message, contains('stage: stream'));
      expect(message, isNot(contains(_secret)));
    });

    test('403 uses a concise reason when the body is empty', () async {
      _useProvider();
      final adapter = _ScriptedAdapter((_, _) => _body('', 403));
      final error = await _translationError(adapter);
      expect(adapter.requests, hasLength(1));
      expect(error, isA<LlmTranslationException>());
      final message = (error as LlmTranslationException).message;
      expect(message, startsWith('OpenCode Go HTTP 403:'));
      expect(message, contains('Model access is not permitted'));
      expect(message, contains('model: glm-5'));
    });

    test('429 honors Retry-After and reuses the same session', () async {
      _useProvider();
      final adapter = _ScriptedAdapter((request, index) {
        if (index == 0) {
          return _body(
            jsonEncode({
              'error': {'message': 'slow down'},
            }),
            429,
            headers: {'retry-after': '0'},
          );
        }
        return _streamBody([_sseContent(), 'data: [DONE]\n\n'], 200);
      });
      final result = await _translate(adapter);
      expect(result.texts, ['你好']);
      expect(adapter.requests, hasLength(2));
      final first = adapter.requests[0];
      final second = adapter.requests[1];
      expect(_header(first, 'x-opencode-session'), isNotEmpty);
      expect(
        _header(first, 'x-opencode-session'),
        _header(second, 'x-opencode-session'),
      );
      expect((second.data as Map)['stream'], isTrue);
      expect((second.data as Map)['model'], 'glm-5');
    });

    test('different sessions remain isolated across HTTP requests', () async {
      _useProvider();
      final adapter = _ScriptedAdapter(
        (_, _) => _streamBody([_sseContent(), 'data: [DONE]\n\n'], 200),
      );
      final client = _dio(adapter);
      addTearDown(client.close);
      await LlmTranslator.translateBatch(
        ['Hello'],
        'zh',
        sessionKey: 'comic:a',
        client: client,
      );
      await LlmTranslator.translateBatch(
        ['Hello'],
        'zh',
        sessionKey: 'comic:b',
        client: client,
      );
      await LlmTranslator.translateBatch(['Hello'], 'zh', client: client);
      expect(adapter.requests, hasLength(3));
      final a = _header(adapter.requests[0], 'x-opencode-session');
      final b = _header(adapter.requests[1], 'x-opencode-session');
      final app = _header(adapter.requests[2], 'x-opencode-session');
      expect(a, isNot(b));
      expect(b, isNot(app));
      expect(app, OpenCodeGoSessionManager.applicationSessionId);
      expect(
        _header(adapter.requests[0], 'user-agent'),
        _header(adapter.requests[1], 'user-agent'),
      );
    });

    test(
      'advanced custom headers override defaults without duplicates',
      () async {
        _useProvider(
          headers: {
            'authorization': 'Custom token',
            'x-opencode-session': 'custom-session',
            'X-Trace': 'trace-1',
          },
        );
        final adapter = _ScriptedAdapter(
          (_, _) => _streamBody([_sseContent(), 'data: [DONE]\n\n'], 200),
        );
        final result = await _translate(adapter);
        expect(result.texts, ['你好']);
        final request = adapter.requests.single;
        expect(
          _headerNames(request).where((name) => name == 'authorization'),
          hasLength(1),
        );
        expect(_header(request, 'authorization'), 'Custom token');
        expect(_header(request, 'x-opencode-session'), 'custom-session');
        expect(_header(request, 'x-trace'), 'trace-1');
        expect(_header(request, 'content-type'), 'application/json');
      },
    );

    test('API key and query credentials never reach translation logs', () async {
      _useProvider(
        url:
            'https://opencode.ai/inference/go/openai/v1?key=sk-url-secret-abcdef12',
      );
      final adapter = _ScriptedAdapter(
        (_, _) => _body(
          jsonEncode({
            'error': {
              'message': 'rejected $_secret at https://x.test/v1?key=$_secret',
            },
          }),
          401,
        ),
      );
      final before = Log.logs.length;
      final error = await _translationError(adapter);
      final newLogs = Log.logs
          .skip(before)
          .map((entry) => '${entry.title}\n${entry.content}')
          .join('\n');
      expect(error, isA<LlmTranslationException>());
      final message = (error as LlmTranslationException).message;
      expect(newLogs, isNot(contains(_secret)));
      expect(newLogs, isNot(contains('sk-url-secret-abcdef12')));
      expect(message, isNot(contains(_secret)));
      expect(message, isNot(contains('sk-url-secret-abcdef12')));
      expect(message, contains('https://opencode.ai/inference/go/openai/v1'));
      expect(newLogs, contains('https://opencode.ai/inference/go/openai/v1'));
    });
  });

  group('OpenCode Go model list', () {
    test('normalizes /models and sends auth and user agent', () async {
      final adapter = _ScriptedAdapter(
        (_, _) => _body(
          jsonEncode({
            'data': [
              {'id': 'glm-5'},
              {'id': 'kimi-k3'},
            ],
          }),
          200,
        ),
      );
      final client = _dio(adapter);
      addTearDown(client.close);
      final models = await LlmTranslator.fetchModels(
        url: 'https://opencode.ai/inference/go',
        key: _secret,
        client: client,
      );
      expect(models, ['glm-5', 'kimi-k3']);
      final request = adapter.requests.single;
      expect(request.method, 'GET');
      expect(
        request.uri.toString(),
        'https://opencode.ai/inference/go/openai/v1/models',
      );
      expect(_header(request, 'authorization'), 'Bearer $_secret');
      expect(_header(request, 'user-agent'), startsWith('VeneraX/'));
      expect(
        adapter.requests.every((r) => r.uri.path.endsWith('/models')),
        isTrue,
      );
    });

    test('accepts data, models and bare-list response shapes', () async {
      for (final entry in [
        (
          {
            'data': [
              {'id': 'one'},
              {'name': 'two'},
              {'model': 'three'},
            ],
          },
          ['one', 'three', 'two'],
        ),
        (
          {
            'models': [
              {'id': 'one'},
              'two',
            ],
          },
          ['one', 'two'],
        ),
        (
          [
            'one',
            {'id': 'two'},
          ],
          ['one', 'two'],
        ),
      ]) {
        final adapter = _ScriptedAdapter(
          (_, _) => _body(jsonEncode(entry.$1), 200),
        );
        final client = _dio(adapter);
        addTearDown(client.close);
        final models = await LlmTranslator.fetchModels(
          url: OpenCodeGoUrls.officialOpenAiBaseUrl,
          key: _secret,
          client: client,
        );
        expect(models, entry.$2);
      }
    });

    test('empty and malformed model lists are readable errors', () async {
      for (final body in [
        '{"data":[]}',
        '{"data":null}',
        '[]',
        'not-json',
        '',
      ]) {
        final adapter = _ScriptedAdapter((_, _) => _body(body, 200));
        final client = _dio(adapter);
        addTearDown(client.close);
        Object? error;
        try {
          await LlmTranslator.fetchModels(
            url: OpenCodeGoUrls.officialOpenAiBaseUrl,
            key: _secret,
            client: client,
          );
        } catch (e) {
          error = e;
        }
        expect(error, isA<LlmTranslationException>(), reason: body);
        expect(error, isNot(isA<RangeError>()), reason: body);
        expect(error.toString(), contains('OpenCode Go'), reason: body);
        expect(error.toString(), isNot(contains(_secret)), reason: body);
      }
    });

    test('non-2xx model list errors are concise and sanitized', () async {
      _useProvider();
      final adapter = _ScriptedAdapter(
        (_, _) => _body(
          jsonEncode({
            'error': {
              'message': 'unauthorized $_secret',
              'code': 'invalid_api_key',
            },
          }),
          401,
        ),
      );
      final client = _dio(adapter);
      addTearDown(client.close);
      Object? error;
      try {
        await LlmTranslator.fetchModels(client: client);
      } catch (e) {
        error = e;
      }
      expect(error, isA<LlmTranslationException>());
      final message = (error as LlmTranslationException).message;
      expect(message, startsWith('OpenCode Go HTTP 401:'));
      expect(message, contains('invalid_api_key'));
      expect(message, contains('stage: model-list'));
      expect(
        message,
        contains('url: https://opencode.ai/inference/go/openai/v1/models'),
      );
      expect(message, isNot(contains(_secret)));
      expect(adapter.requests, hasLength(1));
    });
  });

  group('OpenCode Go error formatting', () {
    test('extracts readable nested messages and strips credentials', () {
      expect(
        OpenCodeGoErrorFormatter.fromBody(
          jsonEncode({
            'error': {
              'message': 'denied Bearer abc.def and $_secret',
              'type': 'permission_error',
            },
          }),
          statusCode: 403,
          apiKey: _secret,
        ),
        'permission_error: denied Bearer *** and ***',
      );
      expect(
        OpenCodeGoErrorFormatter.fromBody(
          'plain text failure involving $_secret\nwith a second line',
          statusCode: 500,
          apiKey: _secret,
        ),
        'plain text failure involving *** with a second line',
      );
    });

    test('uses safe defaults for missing or unknown error bodies', () {
      expect(
        OpenCodeGoErrorFormatter.fromBody('', statusCode: 401),
        'API key is invalid or expired',
      );
      expect(
        OpenCodeGoErrorFormatter.fromBody('', statusCode: 404),
        'API URL, model or endpoint was not found',
      );
      expect(
        OpenCodeGoErrorFormatter.fromBody('', statusCode: 418),
        'Request was rejected by the server',
      );
      expect(
        OpenCodeGoErrorFormatter.fromJson(null, fallback: 'fallback reason'),
        'fallback reason',
      );
    });
  });
}
