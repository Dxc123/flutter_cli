import 'package:json_annotation/json_annotation.dart';

/// 秒级时间戳 ↔ DateTime。
/// 若后端返回毫秒时间戳，去掉 * 1000 与 ~/ 1000，并命名为 MillisTimestampConverter。
class TimestampConverter implements JsonConverter<DateTime?, Object?> {
  const TimestampConverter();

  @override
  DateTime? fromJson(Object? json) {
    final seconds = json is num ? json.toInt() : int.tryParse('$json');
    if (seconds == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
  }

  @override
  int? toJson(DateTime? object) =>
      object == null ? null : object.millisecondsSinceEpoch ~/ 1000;
}
