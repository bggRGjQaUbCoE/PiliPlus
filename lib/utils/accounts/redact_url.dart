/// 会把凭据塞进 query/form 的参数名（匹配时大小写不敏感）
const _credentialParams = [
  'access_key',
  'access_token',
  'refresh_token',
  'csrf',
  'bili_jct',
  'sessdata',
];

/// query / cookie 形态：`key=value`。值里不能吞掉 `;`/`,` 等 cookie 分隔符。
final _credentialReg = RegExp(
  '((?:${_credentialParams.join('|')})=)[^&#\\s;,]*',
  caseSensitive: false,
);

/// JSON 形态：`"access_key":"value"`（保留引号与键名）
final _jsonCredentialReg = RegExp(
  '(["\'](?:${_credentialParams.join('|')})["\']\\s*:\\s*["\'])[^"\']*(["\'])',
  caseSensitive: false,
);

/// 脱敏文本里的凭据值（用于日志与 toast）。
///
/// 保留参数名，只把值替换成 `***`，方便排查是哪个参数；未命中的内容原样返回。
/// [text] 可以是 URL，也可以是包含 URL 的多行错误信息（如 `DioException.toString()`），
/// 或 JSON 请求体（`{"access_key":"..."}`）。
String redactUrl(String text) => text
    .replaceAllMapped(
      _jsonCredentialReg,
      (match) => '${match[1]}***${match[2]}',
    )
    .replaceAllMapped(_credentialReg, (match) => '${match[1]}***');
