// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.

/// A reporting period. The API wants `from` and `to` as ISO timestamps WITH a UTC offset (a bare date answers
/// 422 DATE_NEEDS_TIMEZONE) and rejects a reversed range (INVALID_RANGE) or a too long one (RANGE_TOO_LONG).
class DateRange {
  const DateRange({required this.from, required this.to});

  final DateTime from;
  final DateTime to;

  /// The last [days] days ending at [now].
  factory DateRange.lastDays(int days, {DateTime? now}) {
    final end = now ?? DateTime.now();
    return DateRange(from: end.subtract(Duration(days: days)), to: end);
  }

  Duration get length => to.difference(from);

  /// First problem with the range, or null. [maxDays] is the limit of the report being filtered.
  String? validate({int? maxDays}) {
    if (!to.isAfter(from)) return 'The end must be after the start.';
    if (maxDays != null && length > Duration(days: maxDays)) return 'Choose a period of at most $maxDays days.';
    return null;
  }

  /// Query parameters for the API, in the organization's offset (`+05:30`), so day buckets match what users see.
  Map<String, String> toQuery(Duration offset) => {'from': formatWithOffset(from, offset), 'to': formatWithOffset(to, offset)};

  @override
  bool operator ==(Object other) => other is DateRange && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);
}

/// `2026-12-03T14:05:09+05:30`. The instant is kept; only its wall-clock rendering moves to [offset].
String formatWithOffset(DateTime instant, Duration offset) {
  final shifted = instant.toUtc().add(offset);
  String two(int n) => n.toString().padLeft(2, '0');
  final sign = offset.isNegative ? '-' : '+';
  final abs = offset.abs();
  final stamp = '${shifted.year.toString().padLeft(4, '0')}-${two(shifted.month)}-${two(shifted.day)}'
      'T${two(shifted.hour)}:${two(shifted.minute)}:${two(shifted.second)}';
  return '$stamp$sign${two(abs.inHours)}:${two(abs.inMinutes.remainder(60))}';
}

/// Report limits in days, from the backend (`reports.py`). The summary and runtime report have their own.
abstract final class ReportLimits {
  static const alerts = 366;
  static const availability = 92;
  static const telemetryDaily = 92;
  static const telemetryHourly = 31;
  static const runtime = 31;
}
