# OpenCode Go 集成说明

> 适用代码：`lib/foundation/image_translation/opencode_go.dart`、`lib/foundation/image_translation/llm_translator.dart`、`lib/pages/settings/llm_providers_settings.dart`、`lib/foundation/appdata.dart`、`lib/foundation/app.dart`、`test/opencode_go_test.dart`。
> 本文只描述当前实现；与需求不一致处列在最后一节。

## 1. 能力概览

- OpenCode Go 是图像翻译/LLM 翻译中的一种服务类型（`LlmProviderKind.opencodeGo`，存储值 `opencode_go`，界面名称 **“opencodeGO subscription”**）。
- 走 OpenAI 兼容协议：`POST {base}/chat/completions`，默认流式（SSE），2xx 但无可用内容时**最多一次**降级为非流式重试。
- 自动附带 OpenCode Go 要求的请求头：`User-Agent: VeneraX/<版本>`、`x-opencode-session: ses_venerax_<uuid>`。
- 应用启动时 `App.init()` 先调用 `OpenCodeGoSessionManager.ensureApplicationSession()`（`lib/foundation/app.dart:121`）。
- 不是所有 OpenAI 兼容端点都会加这些头：只有 provider 类型为 `opencodeGo`，或 URL 被识别为官方 OpenCode Go 域名/路径时才启用（`llm_translator.dart:98-100`）。

## 2. 地址与 URL 规范化（`OpenCodeGoUrls`）

| 常量/函数 | 值或行为 |
| --- | --- |
| `officialBaseUrl` | `https://opencode.ai/inference/go` |
| `officialOpenAiBaseUrl` | `https://opencode.ai/inference/go/openai/v1`（保存到设置里的默认地址） |
| `officialChatCompletionsUrl` | `.../openai/v1/chat/completions` |
| `officialModelsUrl` | `.../openai/v1/models` |
| `isOpenCodeGoUrl(raw)` | 仅当 host 为 `opencode.ai` / `www.opencode.ai`，且路径（去掉尾斜杠、小写）等于或以 `/inference/go/`、`/zen/go/` 开头时返回 true；不会匹配“看起来像”的第三方域名。兼容旧版 `/zen/go` 地址。 |
| `baseUrlOf(raw)` | 去空白、去尾斜杠、去尾部 `/chat/completions`；官方 host 下 `/inference/go`、`/inference/go/openai`、`/inference/go/v1` 统一补成 `/inference/go/openai/v1`；`/zen/go` 补成 `/zen/go/v1`（旧地址的路径保持原样，不强制迁移）。自定义第三方地址原样保留，不去重路径。 |
| `chatCompletionsUrlOf(raw)` | `baseUrlOf(raw) + "/chat/completions"` |
| `modelsUrlOf(raw)` | `baseUrlOf(raw) + "/models"` |
| `redact(raw)` | 重建只含 scheme/host/port/path 的 URL，去掉 userinfo、query、fragment，避免出现在错误与日志中的 `?key=` 泄露。用于显示/日志，不用于真实请求。 |

UI 行为：在服务商编辑器中选择 “opencodeGO subscription” 且 URL 为空（或当前 URL 不是 OpenCode Go 地址）时，自动填入 `officialOpenAiBaseUrl`。已保存的普通 `openai` 类型如果 URL 是 OpenCode Go，会被识别并作为 `opencodeGo` 处理（兼容旧配置）。

## 3. 配置方式

入口：设置 → 翻译服务 / Translation services（`lib/pages/settings/llm_providers_settings.dart`，从翻译相关设置进入）。添加/编辑 LLM 服务商时的字段：

1. **Service type**：`AI model`（OpenAI 兼容）、`opencodeGO subscription`、`Google Translate`、`Custom translation script`。
2. **Name**：自定义名称。
3. **URL**：OpenCode Go 时默认 `https://opencode.ai/inference/go/openai/v1`；可粘贴官方短地址或完整 `/chat/completions` 地址，都会规范化。
4. **API Key**：输入框带显示/隐藏切换（`_showKey`），保存后不再完整回显。
5. **Model**：可点“选择模型”调用 `LlmTranslator.fetchModels(url:, key:, opencodeGo:true, headers: ...)` 拉取 `/models` 列表后点选；失败时显示精简错误并允许**手动输入模型 ID**。
6. **Advanced**（可选）：启用后添加自定义请求头。名称不得含空格/冒号，值不得含换行；同名（大小写不敏感）会覆盖默认值，且不产生重复头。高级头同样会参与模型列表请求（自定义脚本/公共翻译除外）。

选择该类型时界面提示：*“opencodeGO requires a stable session header. VeneraMi adds it automatically for each provider and identifies requests with its own User-Agent.”*

存储：`appdata.json` 的 `imageTranslationProviders` 数组，每项类似 `{id, name, url, key, model, kind, advancedEnabled, headers, ...}`；当前生效项由 `imageTranslationActiveProviderId` 指定。**`key` 为明文存储**（注释明确说明），并会随备份同步。旧版单组 `imageTranslationLlmUrl/Key/Model` 只作为迁移来源，翻译器不再读取。

## 4. 请求头（`OpenCodeGoHeaders`）

默认头：

```
Content-Type: application/json
User-Agent: VeneraX/<App.version>        # 版本为空时回退 0.0.0
Authorization: Bearer <apiKey>           # apiKey 非空时
x-opencode-session: <sessionId>          # 仅 chat 请求传入 sessionId 时
```

- 模型列表请求不带 `x-opencode-session`（`build` 未传 sessionId）。
- `merge({defaults, customHeaders})` 先放默认值，再按“头名称大小写不敏感”移除同名默认值并写入自定义拼写与值。
- 普通 OpenAI 兼容 provider 只用 `Content-Type`/`Authorization` + 自定义头，不附加 `VeneraX` UA 与 session。

## 5. Session ID 规则（`OpenCodeGoSessionManager`）

- 前缀 `ses_venerax_`，随机部分使用 `package:uuid`。
- **应用级 session**：`_applicationSessionId`，进程内首次访问时用 `Uuid().v4()` 生成随机值；`ensureApplicationSession()` 在启动时确保它非空；应用重启后会变化。
- **作用域 session**：`sessionIdFor(scope)`，scope 为 `null` 或空白时回退应用级 session；否则按 scope 缓存。首次为该 scope 生成 `uuid.v5(NAMESPACE_URL, 'venerami:$scope')`，因此同一 scope 跨应用重启保持稳定，不同 scope 互相隔离。
- 翻译调用传入 `sessionKey: 'comic:$comicKey'`（`lib/foundation/image_translation/translation_service.dart` 的翻译/预翻译路径），即同一漫画的所有页、重试、重渲染共用同一 session；不会每次 HTTP 请求重新生成，也不按单页轮换。
- 测试可用 `@visibleForTesting resetForTesting()` 重置；常规代码不调用。
- 生成规则与 `test/opencode_go_test.dart` “scopes are stable, independent and default to the app session” 一致。

## 6. 翻译请求与流式解析

- 请求体只有 `model`、`stream`、`messages` 三个键（**不发送 temperature/top_p 等采样参数**，因为部分端点只接受模型固定值）。
- `messages`：system 为解析后的翻译提示词（`LlmPromptStore.resolve`），user 为 JSON 字符串：`{glossary?: {...}, lines: [{id, text}, ...]}`。`glossary` 由 `GlossarySelection.select` 从术语表按当前文本筛选后加入；提示模型保持译名一致。返回 `LlmTranslationResult(texts, glossary)`。
- 流式成功路径：`dio.post` 以 `ResponseType.stream` 读取；根据响应的 `content-type` 是否含 `event-stream` 决定解析方式，交 `LlmTranslator.readCompletion`：
  - 逐块解码 UTF-8、按 SSE 行重组，支持事件被任意切断在 UTF-8/行中间（测试 “collects split SSE content while skipping reasoning and usage”）。
  - 只取 `choices[*].delta.content`（流式）或 `choices[*].message.content`（非流式）；跳过 `reasoning_content`、usage、空 choices、null、缺失、空字符串、非 JSON 的 `data:` 与心跳注释。
  - `data: [DONE]` 结束；空内容抛 `OpenCodeGoEmptyReplyException`。
  - 服务器在 SSE/JSON 里显式返回 `error` 对象时抛 `OpenCodeGoStreamErrorException`（含可读摘要），**不会**因此触发非流式回退。
  - `maxContentChars` 限制回复长度（随输入 payload 长度变化），防止异常超长回复；解析结果要求与输入行数对齐，格式错误会作为内容失败处理。
- 非流式响应也可能是 2xx：即使 `stream:true`，若服务器直接返回普通 JSON，`readCompletion` 也能解析（测试 “parses a successful non-SSE JSON response”）。

### 重试与降级策略（`translateBatch`）

- 每个请求受按服务商分桶的限流器 `_gate` 控制；并发上限对应设置 `imageTranslationLlmConcurrency`（1–4，默认 2），并带 AIMD 退避。
- 单次调用最多 `maxAttempts = 6` 次尝试，且所有重试共享 `totalRetryBudget` 墙钟预算；dio 连接超时 20s、接收超时即 `requestTimeout`，避免僵死连接长期占用并发槽。
- 2xx 但内容为空/不可解析属于 `contentFailure`，计 `contentAttempts`：如果当前是流式，则**只回退一次** `stream:false` 再试；仍失败则按 `maxContentAttempts` 限制终止，不再重复消耗 token。错误信息会标明 `stage: stream` 或 `stage: non-stream-fallback`。
- `clientError`（如 401/403/404/400）与 `fatal` 立即停止，不重试；429 记 `_aimd.onRateLimited` 并尊重 `Retry-After`；5xx/网络错误等 transient 按 `backoff(attempt, retryAfter)` 退避重试，若等待会超出预算则停止。
- 成功解析后 `_aimd.onSuccess(bucket)` 并返回；失败时对最终错误再次 `OpenCodeGoErrorFormatter.sanitize` 后抛出 `LlmTranslationException(message, statusCode)`，并确保包含 `(model: ..., url: <redacted>, stage: ...)` 上下文。

## 7. 模型列表拉取（`LlmTranslator.fetchModels`）

- `GET {base}/models`，请求头规则同上（OpenCode Go 类型/官方地址使用 `OpenCodeGoHeaders.build`，其余用 `merge` 基础头），响应按纯文本读取后自行 `jsonDecode`。
- 支持三种返回形状：`{data: [{id: ...}]}`（OpenAI 风格）、`{models: [...]}`（Ollama 风格）、顶层数组；元素为字符串或含 `id`/`name`/`model` 的对象均可；结果去重前的原始 id 收集后 `sort()` 返回。
- 超时：连接 15s、接收 30s；默认新建独立 `AppDio`，用完关闭（测试可注入 `client`）。
- 错误：空 URL 抛 `LlmTranslationException('LLM API URL not configured')`；非 2xx、无效 JSON、无法解析结构、空列表（`OpenCodeGoEmptyReplyException: OpenCode Go returned no available models`）均会抛出可读异常，UI 捕获后回退手动输入。非 2xx 错误含 `OpenCode Go HTTP <status>:` + 服务器摘要 + `(model list, url: <redacted>, stage: model-list)`。
- 日志：记录 `OpenCode Go model list request: GET <redacted url>` 与 `... response: HTTP <status> url=<redacted url>`，失败记录精简后的错误。

## 8. 错误信息与日志脱敏

- `OpenCodeGoErrorFormatter`：
  - `fromBody(body, statusCode:, apiKey:)`：解析 JSON 错误体（`error.message`、`error.type`/`code`，嵌套 error，或顶层 `message`/`detail`/`msg`）；无法解析的字符串原文作为摘要；空/未知时使用按状态码的默认短句（401 “API key is invalid or expired”、403 “Model access is not permitted or the request was blocked”、404 “API URL, model or endpoint was not found”、429 “Rate limit or quota exceeded”、5xx “Server temporarily unavailable”、其他 4xx “Request was rejected by the server”、其余 “Empty response body”）。
  - 摘要压缩为单行（连续空白折叠为一个空格），最长 **400 字符**（超长截为 397 + `...`）。
  - `sanitize(text, apiKey:)`：把已知 API key 原样替换为 `***`；`Bearer <token>` → `Bearer ***`；匹配 `(sk|ses)-[A-Za-z0-9_-]{8,}` 的令牌 → `***`；所有 `http(s)://...` 通过 `OpenCodeGoUrls.redact` 去掉 userinfo/query/fragment。注意：只对已知 key 做精确替换，URL 仅去掉凭据部分，路径与主机仍保留。
- 日志点：模型列表请求/响应/失败，chat 请求结果（仅 `POST <redacted url> model=<model> stage=<stage> status=<status>`）、内容诊断（`dataEvents/malformedEvents/emptyChoiceEvents/receivedContent/result`，**不记录响应正文**）、失败/空回复/异常摘要，全部经 sanitize 或 redact。测试 “API key and query credentials never reach translation logs” 断言 API key 与 URL 里的 `key=` 均不出现在翻译日志与异常消息中。
- `Log.info` 的 `extra: {'maskDataInLog': true}` 也随请求传入 dio，避免错误日志带出完整载荷。
- 注意：测试/调试日志中的 `model` 名称不是机密；请求体（待翻译文本、术语表、系统提示词）与响应正文本身没有写入上述日志，但其他通用网络日志（如开启 `verboseNetworkLog`）的脱敏程度需由用户自行评估。

## 9. 测试覆盖（`test/opencode_go_test.dart`，共 35 个用例）

- OpenCode Go URL normalization：`accepts official base, OpenAI base and full chat URL`、`preserves custom OpenAI-compatible URLs without duplicates`、`redacts user info, query and fragment from displayed URLs`、`recognises OpenCode Go endpoints without matching lookalikes`。
- OpenCode Go provider configuration：`migrates legacy /zen/go entries without changing their URL`、`keeps ordinary OpenAI-compatible providers unchanged`。
- OpenCode Go request headers：`builds the versioned defaults`、`custom headers override defaults case-insensitively`，以及一条多行用例（默认头/自定义合并行为）。
- OpenCode Go sessions：`scopes are stable, independent and default to the app session`。
- OpenCode Go streaming completion：`collects split SSE content while skipping reasoning and usage`、`safely ignores null, missing and empty choices in SSE`、`reports an empty SSE completion with a readable error`、`keeps reasoning_content out of plain JSON data`、`every invalid streaming content shape is empty, never RangeError`、`malformed JSON response and choices shapes are readable errors`。
- OpenCode Go HTTP and fallback：`ordinary OpenAI-compatible requests get no OpenCode headers`、`sends exactly one streamed request for an SSE success`、`parses a successful non-SSE JSON response`、`falls back after a stream containing only [DONE]`、`falls back once to stream=false after an empty streamed reply`、`stops after the single non-stream fallback and reports details`、`does not fall back when a stream reports an explicit server error`、`401 is readable, sanitized and is not retried`、`403 uses a concise reason when the body is empty`、`429 honors Retry-After and reuses the same session`、`different sessions remain isolated across HTTP requests`、`advanced custom headers override defaults without duplicates`、`API key and query credentials never reach translation logs`。
- OpenCode Go model list：`normalizes /models and sends auth and user agent`、`accepts data, models and bare-list response shapes`、`empty and malformed model lists are readable errors`、`non-2xx model list errors are concise and sanitized`。
- OpenCode Go error formatting：`extracts readable nested messages and strips credentials`、`uses safe defaults for missing or unknown error bodies`。

## 10. 安全注意事项

1. **API Key 明文落盘**：`imageTranslationProviders[].key` 是明文，随应用数据备份/WebDAV 同步。请只把备份文件保存到可信位置；导出分享前知悉其中包含密钥。设置页只做显示掩码，不加密存储。
2. **不要在截图/日志/Issue 中粘贴密钥**，尤其不要附带完整 URL 查询参数；日志已脱敏，但用户手动提供的原始文本无法保证。
3. **自定义请求头可能覆盖默认认证头**：高级设置中同名（如 `authorization`、`x-opencode-session`）会替换默认值；除非明确需要，勿覆盖 `Authorization` 与 session 头，否则会破坏鉴权或会话稳定性。
4. **允许自定义第三方 URL**：`isOpenCodeGoUrl` 只影响是否附加 OpenCode Go 专用头，不能阻止用户把 API key 发送到自填的自定义地址；请确认 URL 可信（HTTP 仅在本地调试网关时考虑）。
5. **会话 ID 可预测但非机密**：作用域 session 由 `uuid.v5(NAMESPACE_URL, 'venerami:<scope>')` 推导，不含密钥，不应被当作认证凭据依赖。
6. **代理/抓包**：请求经应用网络栈（受全局代理设置影响），敏感环境请使用可信网络。
7. **OpenCode Go 服务的配额/计费**由服务端决定；应用只做重试退避与一次非流式回退，无法避免因服务端返回 2xx 空内容产生的计费。

## 11. 需求与实现差距 / 未完成项

- **未实现“按漫画/按请求轮换 session”**：实现是应用级 v4 随机 + 作用域级 v5 稳定 ID，这是有意设计；如果需求期待每次请求新 session，则与代码不符。
- **未实现独立设置项配置请求头开关**：session 与 UA 自动注入，无单独 UI 开关；仅高级头可覆盖。
- **没有本地模型价格/用量统计/余额查询**：代码未实现 OpenCode Go 账户用量或余额展示。
- **模型列表无缓存**：每次点击选择模型都实时请求 `/models`；离线时只能手动输入模型 ID。需求如要求缓存/离线模型列表，属未实现。
- **模型能力过滤未实现**：仅按 `id/name/model` 取字符串并排序，不区分是否支持流式或视觉；不支持自动预检。
- **UI 名称混用**：服务类型显示为 “opencodeGO subscription”，代码/日志用 “OpenCode Go”，属既有文案不统一。
- **错误信息语言为英文**（除个别通用界面文案外），多语言化未覆盖这些错误字符串。
- **日志脱敏只覆盖 OpenCode Go 相关消息和通用 Bearer/sk-/ses- 正则**；其他自定义头值（如 `X-Api-Key: ...` 且值不是 sk-/ses- 前缀）若被服务端回显进错误体，可能不被正则识别——但已知 `apiKey` 会精确替换。此类未知令牌的泄露防护属后续增强项。
