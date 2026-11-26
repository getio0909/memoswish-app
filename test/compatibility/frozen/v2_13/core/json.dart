/// JSON 解析辅助函数。
///
/// 所有协议模型均手写 `fromJson` / `toJson`（不使用代码生成），
/// 这里集中处理类型校验、缺省值与 RFC 3339 时间格式，保证与 Rust 端
/// `serde` + `chrono` 的输出逐字节兼容（便于契约测试做 JSON 级别比对）。
library;

import 'errors.dart';

/// JSON 对象类型别名。
typedef JsonMap = Map<String, dynamic>;

/// 将任意值转换为 [JsonMap]，类型不符时抛出 [ProtocolException]。
JsonMap asJsonMap(Object? value, [String context = 'value']) {
  if (value is Map<String, dynamic>) {
    return value;
  }
  if (value is Map) {
    return value.map((k, v) => MapEntry(k.toString(), v));
  }
  throw ProtocolException('expected JSON object for $context, got ${value.runtimeType}');
}

/// 将任意值转换为 JSON 数组。
List<dynamic> asJsonList(Object? value, [String context = 'value']) {
  if (value is List) {
    return value;
  }
  throw ProtocolException('expected JSON array for $context, got ${value.runtimeType}');
}

/// 读取 JSON 字段的扩展方法集合。
extension JsonRead on JsonMap {
  /// 读取必填字符串字段。
  String reqString(String key) {
    final v = this[key];
    if (v is String) {
      return v;
    }
    throw ProtocolException('field "$key" must be a string, got ${v.runtimeType}');
  }

  /// 读取可选字符串字段（缺失或 null 返回 null）。
  String? optString(String key) {
    final v = this[key];
    if (v == null) {
      return null;
    }
    if (v is String) {
      return v;
    }
    throw ProtocolException('field "$key" must be a string or null, got ${v.runtimeType}');
  }

  /// 读取必填整数字段。
  int reqInt(String key) {
    final v = this[key];
    if (v is int) {
      return v;
    }
    // 兼容 1.0 这类以浮点表示的整数
    if (v is double && v == v.truncateToDouble()) {
      return v.toInt();
    }
    throw ProtocolException('field "$key" must be an integer, got ${v.runtimeType}');
  }

  /// 读取可选整数字段，缺失时返回 [fallback]。
  int intOr(String key, int fallback) {
    if (this[key] == null) {
      return fallback;
    }
    return reqInt(key);
  }

  /// 读取必填数值字段（整数会被提升为 double）。
  double reqDouble(String key) {
    final v = this[key];
    if (v is num) {
      return v.toDouble();
    }
    throw ProtocolException('field "$key" must be a number, got ${v.runtimeType}');
  }

  /// 读取可选数值字段。
  double? optDouble(String key) {
    final v = this[key];
    if (v == null) {
      return null;
    }
    if (v is num) {
      return v.toDouble();
    }
    throw ProtocolException('field "$key" must be a number or null, got ${v.runtimeType}');
  }

  /// 读取必填布尔字段。
  bool reqBool(String key) {
    final v = this[key];
    if (v is bool) {
      return v;
    }
    throw ProtocolException('field "$key" must be a boolean, got ${v.runtimeType}');
  }

  /// 读取可选布尔字段，缺失时返回 [fallback]。
  bool boolOr(String key, bool fallback) {
    if (this[key] == null) {
      return fallback;
    }
    return reqBool(key);
  }

  /// 读取字符串数组（缺失时返回空数组）。
  List<String> stringList(String key) {
    final v = this[key];
    if (v == null) {
      return const [];
    }
    return asJsonList(v, key)
        .map((e) {
          if (e is String) {
            return e;
          }
          throw ProtocolException('field "$key" must contain only strings');
        })
        .toList(growable: false);
  }

  /// 读取整数数组（缺失时返回空数组）。
  List<int> intList(String key) {
    final v = this[key];
    if (v == null) {
      return const [];
    }
    return asJsonList(v, key)
        .map((e) {
          if (e is int) {
            return e;
          }
          throw ProtocolException('field "$key" must contain only integers');
        })
        .toList(growable: false);
  }

  /// 读取必填对象并用 [parse] 解析。
  T reqObject<T>(String key, T Function(JsonMap) parse) {
    final v = this[key];
    if (v == null) {
      throw ProtocolException('missing required object field "$key"');
    }
    return parse(asJsonMap(v, key));
  }

  /// 读取可选对象。
  T? optObject<T>(String key, T Function(JsonMap) parse) {
    final v = this[key];
    if (v == null) {
      return null;
    }
    return parse(asJsonMap(v, key));
  }

  /// 读取对象数组（缺失时返回空数组）。
  List<T> objectList<T>(String key, T Function(JsonMap) parse) {
    final v = this[key];
    if (v == null) {
      return const [];
    }
    return asJsonList(v, key).map((e) => parse(asJsonMap(e, key))).toList(growable: false);
  }

  /// 读取必填 RFC 3339 时间字段（统一转换为 UTC）。
  DateTime reqDateTime(String key) => parseRfc3339(reqString(key), key);

  /// 读取可选 RFC 3339 时间字段。
  DateTime? optDateTime(String key) {
    final s = optString(key);
    return s == null ? null : parseRfc3339(s, key);
  }
}

/// 解析 RFC 3339 时间字符串为 UTC [DateTime]。
DateTime parseRfc3339(String value, [String context = 'datetime']) {
  final parsed = DateTime.tryParse(value);
  if (parsed == null) {
    throw ProtocolException('field "$context" is not a valid RFC 3339 datetime: $value');
  }
  return parsed.toUtc();
}

/// 将时间格式化为与 Rust `chrono` 默认序列化一致的 RFC 3339 UTC 字符串。
///
/// 无亚秒部分时输出 `2026-09-21T13:33:20Z`；有毫秒/微秒时输出最短的小数位
/// （3 或 6 位），与 chrono 的 `AutoSi` 行为一致。
String formatRfc3339(DateTime value) {
  final t = value.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  final base =
      '${t.year.toString().padLeft(4, '0')}-${two(t.month)}-${two(t.day)}'
      'T${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  final micros = t.millisecond * 1000 + t.microsecond;
  if (micros == 0) {
    return '${base}Z';
  }
  if (t.microsecond == 0) {
    return '$base.${t.millisecond.toString().padLeft(3, '0')}Z';
  }
  return '$base.${micros.toString().padLeft(6, '0')}Z';
}

/// 构造 JSON 时仅在值非 null 时写入字段（对应 serde 的 `skip_serializing_if`）。
void putIfNotNull(JsonMap map, String key, Object? value) {
  if (value != null) {
    map[key] = value;
  }
}
