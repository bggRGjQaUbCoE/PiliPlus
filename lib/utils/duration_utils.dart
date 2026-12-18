import 'dart:math' show pow;

abstract final class DurationUtils {
  static String formatDuration(num? seconds) {
    // 负值（如 -5）是上游脏数据：clamp 到 0，不要输出 `-1:-1…` 这类残字。
    if (seconds == null || seconds <= 0) {
      return '00:00';
    }
    int h = seconds ~/ 3600;
    seconds %= 3600;
    int m = seconds ~/ 60;
    seconds %= 60;
    String sms = seconds is double
        ? seconds.toStringAsFixed(3).padLeft(6, '0')
        : seconds.toString().padLeft(2, '0');
    return h == 0
        ? "${m.toString().padLeft(2, '0')}:$sms"
        : "${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:$sms";
  }

  static final _splitRegex = RegExp(r'[:：]');
  static int parseDuration(String? data) {
    if (data == null || data.isEmpty) {
      return 0;
    }
    final parts = data.split(_splitRegex);
    // 超过 3 段（时:分:秒）或任一段不是纯数字都是非法输入：返回 0，
    // 不让 `int.parse` 的 FormatException 冒到模型构造/下载链路。
    if (parts.length > 3) return 0;
    final split = <int>[];
    for (final part in parts.reversed) {
      final value = int.tryParse(part.trim());
      if (value == null || value < 0) return 0;
      split.add(value);
    }
    int duration = 0;
    for (int i = 0; i < split.length; i++) {
      duration += split[i] * pow(60, i).toInt();
    }
    return duration;
  }

  static String formatDurationBetween(int startMillis, int endMillis) =>
      formatTimeDuration(Duration(milliseconds: endMillis - startMillis));

  static String formatTimeDuration(Duration duration) {
    final inDays = duration.inDays;
    final daysLeft = inDays % 365;
    final years = inDays ~/ 365;
    final months = daysLeft ~/ 30;
    final days = daysLeft % 30;
    final hours = duration.inHours % 24;
    final minutes = duration.inMinutes % 60;

    final format = StringBuffer();

    if (years > 0) format.write('$years年');
    if (months > 0) format.write('$months月');
    if (days > 0) format.write('$days天');
    if (hours > 0) format.write('$hours小时');
    if (minutes > 0) format.write('$minutes分钟');

    return format.toString();
  }
}
