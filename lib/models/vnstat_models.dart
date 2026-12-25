/// A single traffic sample: five minutes, one hour, one day, month, or year,
/// depending on which vnStat query produced it.
class TrafficEntry {
  const TrafficEntry({
    required this.date,
    required this.rx,
    required this.tx,
  });

  final DateTime date;

  /// Bytes received (download).
  final int rx;

  /// Bytes sent (upload).
  final int tx;

  int get total => rx + tx;

  static int _toInt(Object? value) =>
      value is num ? value.toInt() : int.tryParse('$value') ?? 0;

  factory TrafficEntry.fromJson(Map<String, dynamic> json) {
    final dateJson =
        (json['date'] as Map?)?.cast<String, dynamic>() ?? const {};
    final timeJson =
        (json['time'] as Map?)?.cast<String, dynamic>() ?? const {};
    final month = _toInt(dateJson['month']);
    final day = _toInt(dateJson['day']);
    return TrafficEntry(
      date: DateTime(
        _toInt(dateJson['year']),
        month <= 0 ? 1 : month,
        day <= 0 ? 1 : day,
        _toInt(timeJson['hour']),
        _toInt(timeJson['minute']),
      ),
      rx: _toInt(json['rx']),
      tx: _toInt(json['tx']),
    );
  }
}

/// Active billing window computed from a custom cycle reset day (1..28).
class BillingCycle {
  const BillingCycle({
    required this.start,
    required this.endExclusive,
    required this.resetDay,
    required this.totalDays,
    required this.elapsedDays,
    required this.daysRemaining,
  });

  final DateTime start;
  final DateTime endExclusive;
  final int resetDay;
  final int totalDays;
  final int elapsedDays;

  /// Remaining days in this cycle, inclusive of today (minimum 1).
  final int daysRemaining;

  DateTime get endInclusive => endExclusive.subtract(const Duration(days: 1));

  String get key =>
      '${start.year}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}';

  bool get isCalendarMonth => resetDay == 1;

  BillingCycle get previous {
    final prevStart = DateTime(start.year, start.month - 1, resetDay);
    final prevTotal = start.difference(prevStart).inDays;
    return BillingCycle(
      start: prevStart,
      endExclusive: start,
      resetDay: resetDay,
      totalDays: prevTotal,
      elapsedDays: prevTotal,
      daysRemaining: 0,
    );
  }

  factory BillingCycle.forDate(DateTime now, int resetDay) {
    final day = resetDay.clamp(1, 28);
    final today = DateTime(now.year, now.month, now.day);
    final start = today.day >= day
        ? DateTime(today.year, today.month, day)
        : DateTime(today.year, today.month - 1, day);
    final endExclusive = DateTime(start.year, start.month + 1, day);
    final totalDays = endExclusive.difference(start).inDays;
    final elapsedDays = (today.difference(start).inDays + 1).clamp(1, totalDays);
    final daysRemaining =
    endExclusive.difference(today).inDays.clamp(1, totalDays);

    return BillingCycle(
      start: start,
      endExclusive: endExclusive,
      resetDay: day,
      totalDays: totalDays,
      elapsedDays: elapsedDays,
      daysRemaining: daysRemaining,
    );
  }
}

/// Everything the dashboard needs, parsed from vnStat JSON output.
class VnstatData {
  const VnstatData({
    required this.interfaceName,
    required this.updated,
    this.created,
    this.totalRx = 0,
    this.totalTx = 0,
    this.fiveMinutes = const [],
    this.hours = const [],
    this.months = const [],
    this.days = const [],
    this.topDays = const [],
    this.years = const [],
  });

  final String interfaceName;
  final DateTime updated;
  final DateTime? created;

  /// Cumulative counters since tracking began.
  final int totalRx;
  final int totalTx;

  /// Five-minute samples, oldest first.
  final List<TrafficEntry> fiveMinutes;

  /// Hourly samples, oldest first.
  final List<TrafficEntry> hours;

  final List<TrafficEntry> months;
  final List<TrafficEntry> days;

  /// Busiest days, most traffic first.
  final List<TrafficEntry> topDays;

  final List<TrafficEntry> years;

  int get totalBytes => totalRx + totalTx;

  /// Best available start date for local tracking history.
  DateTime get firstTrackedDate {
    if (created != null) return created!;
    if (days.isNotEmpty) return days.first.date;
    if (months.isNotEmpty) return months.first.date;
    if (years.isNotEmpty) return years.first.date;
    return updated;
  }

  /// Last [count] five-minute samples.
  List<TrafficEntry> lastFiveMinutes(int count) {
    if (fiveMinutes.length <= count) return fiveMinutes;
    return fiveMinutes.sublist(fiveMinutes.length - count);
  }

  /// Last [count] hourly samples.
  List<TrafficEntry> lastHours(int count) {
    if (hours.length <= count) return hours;
    return hours.sublist(hours.length - count);
  }

  List<TrafficEntry> daysInCycle(BillingCycle cycle) {
    return days.where((entry) {
      final d = DateTime(entry.date.year, entry.date.month, entry.date.day);
      return !d.isBefore(cycle.start) && d.isBefore(cycle.endExclusive);
    }).toList(growable: false);
  }

  TrafficEntry? cycleSummary(BillingCycle cycle) {
    if (cycle.isCalendarMonth) {
      final monthEntry = entryForMonth(cycle.start.year, cycle.start.month);
      if (monthEntry != null) return monthEntry;
    }
    final matching = daysInCycle(cycle);
    if (matching.isEmpty) return null;
    var rx = 0;
    var tx = 0;
    for (final entry in matching) {
      rx += entry.rx;
      tx += entry.tx;
    }
    return TrafficEntry(date: cycle.start, rx: rx, tx: tx);
  }

  TrafficEntry? entryForMonth(int year, int month) {
    for (final entry in months) {
      if (entry.date.year == year && entry.date.month == month) return entry;
    }
    return null;
  }

  TrafficEntry? entryForDay(DateTime day) {
    for (final entry in days) {
      if (entry.date.year == day.year &&
          entry.date.month == day.month &&
          entry.date.day == day.day) {
        return entry;
      }
    }
    return null;
  }
}

/// Parses the `vnstat --json` payload (jsonversion 2).
class VnstatParser {
  const VnstatParser._();

  static VnstatData parse(Map<String, dynamic> json) {
    final interfaces = json['interfaces'];
    if (interfaces is! List || interfaces.isEmpty) {
      throw const FormatException('vnStat reported no interfaces.');
    }
    final iface = interfaces.first as Map<String, dynamic>;
    final traffic =
        (iface['traffic'] as Map?)?.cast<String, dynamic>() ?? const {};
    final total = (traffic['total'] as Map?)?.cast<String, dynamic>() ?? {};

    return VnstatData(
      interfaceName: '${iface['name'] ?? ''}'.trim(),
      updated: _parseDateTime(iface['updated']) ?? DateTime.now(),
      created: _parseDateTime(iface['created']),
      totalRx: _toInt(total['rx']),
      totalTx: _toInt(total['tx']),
      fiveMinutes: _entries(traffic['fiveminute']),
      hours: _entries(traffic['hour']),
      months: _entries(traffic['month']),
      days: _entries(traffic['day']),
      topDays: _entries(traffic['top']),
      years: _entries(traffic['year']),
    );
  }

  /// Combines partial parses, e.g. `--json m`, `--json d` and `--json h`.
  static VnstatData merge(VnstatData a, VnstatData b) {
    DateTime? earliestCreated = a.created;
    if (b.created != null &&
        (earliestCreated == null || b.created!.isBefore(earliestCreated))) {
      earliestCreated = b.created;
    }

    return VnstatData(
      interfaceName:
      a.interfaceName.isNotEmpty ? a.interfaceName : b.interfaceName,
      updated: a.updated.isAfter(b.updated) ? a.updated : b.updated,
      created: earliestCreated,
      totalRx: a.totalRx >= b.totalRx ? a.totalRx : b.totalRx,
      totalTx: a.totalTx >= b.totalTx ? a.totalTx : b.totalTx,
      fiveMinutes:
      a.fiveMinutes.isNotEmpty ? a.fiveMinutes : b.fiveMinutes,
      hours: a.hours.isNotEmpty ? a.hours : b.hours,
      months: a.months.isNotEmpty ? a.months : b.months,
      days: a.days.isNotEmpty ? a.days : b.days,
      topDays: a.topDays.isNotEmpty ? a.topDays : b.topDays,
      years: a.years.isNotEmpty ? a.years : b.years,
    );
  }

  static DateTime? _parseDateTime(Object? raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    final date = (map['date'] as Map?)?.cast<String, dynamic>();
    if (date == null) return null;
    final year = _toInt(date['year']);
    final month = _toInt(date['month']);
    final day = _toInt(date['day']);
    if (year <= 0 || month <= 0 || day <= 0) return null;
    final time = (map['time'] as Map?)?.cast<String, dynamic>() ?? const {};
    return DateTime(
      year,
      month,
      day,
      _toInt(time['hour']),
      _toInt(time['minute']),
    );
  }

  static List<TrafficEntry> _entries(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => TrafficEntry.fromJson(e.cast<String, dynamic>()))
        .toList(growable: false);
  }

  static int _toInt(Object? value) =>
      value is num ? value.toInt() : int.tryParse('$value') ?? 0;
}