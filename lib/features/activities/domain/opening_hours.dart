/// Évalue le tag OpenStreetMap `opening_hours` (sous-ensemble courant de la
/// syntaxe : jours, plages horaires, `off`, `24/7`).
abstract final class OpeningHours {
  static const _days = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];

  /// true/false si les horaires sont compris, null sinon (ex. jours fériés,
  /// mois, syntaxe non gérée).
  static bool? isOpenNow(String? value, DateTime now) {
    if (value == null || value.trim().isEmpty) {
      return null;
    }

    final text = value.trim();

    if (text == '24/7') {
      return true;
    }

    final today = now.weekday - 1;
    final minutes = now.hour * 60 + now.minute;
    bool? result;

    for (final rawRule in text.split(';')) {
      final rule = rawRule.trim();

      if (rule.isEmpty) {
        continue;
      }

      final parsed = _parseRule(rule);

      if (parsed == null) {
        return null;
      }

      final (days, ranges) = parsed;
      final coversToday = days.contains(today);
      final coversYesterday = days.contains((today + 6) % 7);

      if (!coversToday && !coversYesterday) {
        continue;
      }

      var open = false;

      for (final (start, end) in ranges) {
        if (end > start) {
          open |= coversToday && minutes >= start && minutes < end;
        } else if (end < start) {
          // Plage qui passe minuit (ex. 20:00-02:00).
          open |= (coversToday && minutes >= start) ||
              (coversYesterday && minutes < end);
        }
      }

      if (coversToday) {
        result = open;
      } else if (open) {
        result = true;
      }
    }

    return result ?? false;
  }

  static (Set<int>, List<(int, int)>)? _parseRule(String rule) {
    final match = RegExp(r'^([A-Za-z,\- ]*?)\s*((?:\d{1,2}:\d{2}\s*-\s*\d{1,2}:\d{2}(?:\s*,\s*)?)+|off|closed)$')
        .firstMatch(rule);

    if (match == null) {
      return null;
    }

    final days = _parseDays(match.group(1)!.trim());

    if (days == null) {
      return null;
    }

    final times = match.group(2)!;

    if (times == 'off' || times == 'closed') {
      return (days, const []);
    }

    final ranges = <(int, int)>[];

    for (final range in times.split(',')) {
      final parts = RegExp(r'(\d{1,2}):(\d{2})\s*-\s*(\d{1,2}):(\d{2})')
          .firstMatch(range.trim());

      if (parts == null) {
        return null;
      }

      ranges.add((
        int.parse(parts.group(1)!) * 60 + int.parse(parts.group(2)!),
        int.parse(parts.group(3)!) * 60 + int.parse(parts.group(4)!),
      ));
    }

    return (days, ranges);
  }

  static Set<int>? _parseDays(String text) {
    if (text.isEmpty) {
      return {0, 1, 2, 3, 4, 5, 6};
    }

    final days = <int>{};

    for (final part in text.split(',')) {
      final bounds = part.trim().split('-');
      final from = _days.indexOf(bounds.first.trim());
      final to = bounds.length == 1 ? from : _days.indexOf(bounds.last.trim());

      if (bounds.length > 2 || from < 0 || to < 0) {
        return null;
      }

      for (var day = from;; day = (day + 1) % 7) {
        days.add(day);

        if (day == to) {
          break;
        }
      }
    }

    return days;
  }
}
