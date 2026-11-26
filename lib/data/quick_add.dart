import 'clock.dart';
import 'local_date.dart';
import 'models.dart';

/// What a piece of quick-add text was understood as.
enum QuickAddKind { date, time, repeat, list }

/// A stretch of the typed text that was understood, for highlighting it: [start] to
/// [end] (exclusive) are offsets into [QuickAdd.text].
class QuickAddMatch {
  const QuickAddMatch(this.kind, this.start, this.end);

  final QuickAddKind kind;
  final int start;
  final int end;

  @override
  bool operator ==(Object other) =>
      other is QuickAddMatch &&
      other.kind == kind &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(kind, start, end);

  @override
  String toString() => 'QuickAddMatch(${kind.name}, $start-$end)';
}

/// What [QuickAddParser.parse] understood.
class QuickAdd {
  const QuickAdd({
    required this.text,
    required this.title,
    this.dueDate,
    this.dueTime,
    this.repeat = Repeat.none,
    this.list,
    this.matches = const [],
  });

  /// What was typed.
  final String text;

  /// [text] without the understood phrases, tidied: the task's title.
  final String title;

  final LocalDate? dueDate;

  /// Minutes after midnight; only set with [dueDate].
  final int? dueTime;
  final Repeat repeat;

  /// The list named with `#name`, if it matched one.
  final TaskList? list;

  /// The understood stretches of [text], in order.
  final List<QuickAddMatch> matches;

  bool get understoodAnything => matches.isNotEmpty;

  @override
  String toString() =>
      'QuickAdd("$title", due: $dueDate'
      '${dueTime == null ? '' : ' ${formatMinutes(dueTime!)}'}, '
      'repeat: ${repeat.name}, list: ${list?.name})';
}

/// Turns quick-add text such as "call mom fri 5pm #family" into a title, a due date and
/// time, a repeat and a list. Pure: the [clock] gives today and now, [lists] the names
/// `#name` can match.
///
/// To keep titles like "Read Friday Night Lights" intact, it is conservative:
///
/// * Dates, times and repeats are read from the **end** of the text only: it peels
///   understood phrases off the end and stops at the first word that isn't part of one.
///   "Watch Friday Night Lights on friday" is due Friday and keeps its title.
/// * At the **start**, only today, tonight and tomorrow (tmrw, tmr) count, plus a time
///   right after them: "tomorrow 9am water plants".
/// * Each kind counts once: in "Thank God it's Friday tomorrow", tomorrow is the date and
///   Friday stays in the title.
/// * Words that are often part of a title need context: "morning", "afternoon",
///   "evening" and "night" only count after a date ("fri evening") or as "this
///   morning" / "in the morning"; a bare weekday doesn't count after "the" or "a" ("go
///   out in the sun"); a bare number only counts as a time after "at" ("at 5"); a day of
///   the month needs "the", "on" or "by" ("on the 5th", "by 1st"), not "Beethoven's 5th".
/// * Text in double quotes is never read: `Read "Friday" tomorrow`.
/// * `#name` tags work anywhere; a tag that matches no list stays in the title.
/// * If nothing would be left for the title, nothing is understood.
///
/// A bare weekday or "this fri" is the coming one, today included; "next fri" is Friday
/// of next week, and "next week" its Monday (weeks start on Monday).
///
/// Times without am/pm: 1 to 6 mean afternoon (at 5 is 17:00), 7 to 11 morning, 12 noon;
/// "evening", "night" and "tonight" make them pm. A time with no date is today, or
/// tomorrow if that time has passed; a repeat with no date starts then too.
class QuickAddParser {
  QuickAddParser({this.clock = const SystemClock(), this.lists = const []});

  final Clock clock;
  final List<TaskList> lists;

  QuickAdd parse(String text) => _Scan(this, text).run();

  /// The list `#tag` names: same name ignoring case, spaces and dashes, or else the only
  /// list whose name starts with it.
  TaskList? findList(String tag) {
    final key = _listKey(tag);
    if (key.isEmpty) return null;
    for (final list in lists) {
      if (_listKey(list.name) == key) return list;
    }
    if (key.length < 2) return null;
    final starting = [
      for (final list in lists)
        if (_listKey(list.name).startsWith(key)) list,
    ];
    return starting.length == 1 ? starting.single : null;
  }

  static String _listKey(String name) =>
      name.toLowerCase().replaceAll(RegExp(r"[\s_\-.'’]"), '');
}

enum _PartOfDay { morning, afternoon, evening, night }

const Map<_PartOfDay, int> _partOfDayMinutes = {
  _PartOfDay.morning: 9 * 60,
  _PartOfDay.afternoon: 14 * 60,
  _PartOfDay.evening: 18 * 60,
  _PartOfDay.night: 20 * 60,
};

enum _Meridiem { am, pm, h24, unknown }

class _Time {
  const _Time(this.hour, this.minute, this.meridiem);

  final int hour;
  final int minute;
  final _Meridiem meridiem;
}

class _Token {
  const _Token({
    required this.start,
    required this.end,
    required this.rawStart,
    required this.rawEnd,
    required this.word,
    required this.quoted,
  });

  /// The word without the punctuation around it, for highlighting.
  final int start;
  final int end;

  /// The whole whitespace-separated chunk, removed from the title.
  final int rawStart;
  final int rawEnd;

  /// Lower case, for matching.
  final String word;

  /// Inside double quotes: never read.
  final bool quoted;
}

class _Phrase {
  _Phrase(
    this.kind,
    this.first,
    this.last, {
    this.date,
    this.weakDate = false,
    this.time,
    this.partOfDay,
    this.repeat,
  });

  final QuickAddKind kind;

  /// Token indexes, inclusive. [first] moves left to take in "at", "on" and the like.
  int first;
  final int last;

  final LocalDate? date;

  /// [date] only applies when no other date is given ("this morning").
  final bool weakDate;
  final _Time? time;
  final _PartOfDay? partOfDay;
  final Repeat? repeat;
}

/// What the phrases taken so far say.
class _Found {
  LocalDate? date;
  LocalDate? weakDate;
  _Time? time;
  _PartOfDay? partOfDay;
  Repeat? repeat;

  bool accepts(_Phrase p) =>
      !(p.date != null && !p.weakDate && date != null) &&
      !(p.time != null && time != null) &&
      !(p.partOfDay != null && partOfDay != null) &&
      !(p.repeat != null && repeat != null);

  void add(_Phrase p) {
    if (p.date != null) {
      if (p.weakDate) {
        weakDate ??= p.date;
      } else {
        date = p.date;
      }
    }
    time ??= p.time;
    partOfDay ??= p.partOfDay;
    repeat ??= p.repeat;
  }
}

const Map<String, int> _weekdays = {
  'mon': 1, 'monday': 1, //
  'tue': 2, 'tues': 2, 'tuesday': 2,
  'wed': 3, 'weds': 3, 'wednesday': 3,
  'thu': 4, 'thur': 4, 'thurs': 4, 'thursday': 4,
  'fri': 5, 'friday': 5,
  'sat': 6, 'saturday': 6,
  'sun': 7, 'sunday': 7,
};

const Map<String, int> _months = {
  'jan': 1, 'january': 1, 'feb': 2, 'february': 2, 'mar': 3, 'march': 3, //
  'apr': 4, 'april': 4, 'may': 5, 'jun': 6, 'june': 6, 'jul': 7, 'july': 7,
  'aug': 8, 'august': 8, 'sep': 9, 'sept': 9, 'september': 9,
  'oct': 10, 'october': 10, 'nov': 11, 'november': 11, 'dec': 12, 'december': 12,
};

const Map<String, int> _countWords = {
  'a': 1, 'an': 1, 'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, //
  'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10, 'eleven': 11,
  'twelve': 12,
};

const Map<String, _PartOfDay> _partsOfDay = {
  'morning': _PartOfDay.morning,
  'afternoon': _PartOfDay.afternoon,
  'evening': _PartOfDay.evening,
  'night': _PartOfDay.night,
};

/// Words that may stand before a phrase of each kind and go with it.
const Map<QuickAddKind, Set<String>> _connectors = {
  QuickAddKind.date: {'on', 'by', 'due', 'for'},
  QuickAddKind.time: {'at', 'by', 'around', 'due', '@'},
};

const Set<String> _articles = {'the', 'a', 'an'};
const Set<String> _startWords = {'today', 'tonight', 'tomorrow', 'tmrw', 'tmr'};
const String _leadingPunctuation = '"\'“”‘’([{';
const String _trailingPunctuation = '"\'“”‘’)]},.;:!?';

final RegExp _quotedText = RegExp(r'"[^"]*"|“[^”]*”');
final RegExp _clockWithMeridiem = RegExp(
  r'^(\d{1,2})(?::(\d{2}))?(am|pm|a\.m|p\.m)$',
);
final RegExp _meridiemWord = RegExp(r'^(am|pm|a\.m|p\.m)$');
final RegExp _clockNumber = RegExp(r'^(\d{1,2})(?::(\d{2}))?$');
final RegExp _clock24 = RegExp(r'^(\d{1,2}):(\d{2})$');
final RegExp _ordinal = RegExp(r'^(\d{1,2})(st|nd|rd|th)$');
final RegExp _dayNumber = RegExp(r'^\d{1,2}$');
final RegExp _year = RegExp(r'^\d{4}$');
final RegExp _usDate = RegExp(r'^(\d{1,2})/(\d{1,2})(?:/(\d{2}|\d{4}))?$');
final RegExp _number = RegExp(r'^\d{1,3}$');

/// One parse: the tokens, what's been taken, and what it means.
class _Scan {
  _Scan(this.parser, this.text)
    : now = parser.clock.now(),
      tokens = _tokenize(text) {
    today = LocalDate.fromDateTime(now);
    taken = List.filled(tokens.length, false);
  }

  final QuickAddParser parser;
  final String text;
  final DateTime now;
  final List<_Token> tokens;
  late final LocalDate today;
  late final List<bool> taken;
  final List<_Phrase> phrases = [];
  final _Found found = _Found();
  TaskList? list;

  QuickAdd run() {
    _takeListTag();
    _takeTrailing();
    _takeLeading();

    final title = _title();
    if (title.isEmpty) return QuickAdd(text: text, title: text.trim());

    var date = found.date ?? found.weakDate;
    final time = _resolveTime();
    final repeat = found.repeat ?? Repeat.none;
    if (date == null && (time != null || repeat != Repeat.none)) {
      final passed = time != null && time <= now.hour * 60 + now.minute;
      date = passed ? today.addDays(1) : today;
    }
    final matches = [
      for (final p in phrases)
        QuickAddMatch(p.kind, tokens[p.first].start, tokens[p.last].end),
    ]..sort((a, b) => a.start.compareTo(b.start));
    return QuickAdd(
      text: text,
      title: title,
      dueDate: date,
      dueTime: date == null ? null : time,
      repeat: repeat,
      list: list,
      matches: matches,
    );
  }

  /// The first `#name` that matches a list, anywhere.
  void _takeListTag() {
    for (var i = 0; i < tokens.length; i++) {
      final token = tokens[i];
      if (token.quoted || !_isTag(token)) continue;
      final match = parser.findList(token.word.substring(1));
      if (match == null) continue;
      list = match;
      _take(_Phrase(QuickAddKind.list, i, i));
      return;
    }
  }

  /// Peels phrases off the end until a word isn't part of one. Tags are skipped.
  void _takeTrailing() {
    var j = tokens.length - 1;
    while (j >= 0) {
      if (taken[j] || (!tokens[j].quoted && _isTag(tokens[j]))) {
        j--;
        continue;
      }
      if (tokens[j].quoted) return;
      final phrase = _longestEndingAt(j);
      if (phrase == null || !found.accepts(phrase)) return;
      _take(phrase);
      j = phrase.first - 1;
    }
  }

  /// today / tonight / tomorrow as the first word, and a time right after it.
  void _takeLeading() {
    if (found.date != null) return;
    var s = 0;
    while (s < tokens.length && taken[s]) {
      s++;
    }
    if (s >= tokens.length || tokens[s].quoted) return;
    if (!_startWords.contains(tokens[s].word)) return;
    final day = _exact(s, s);
    if (day == null || !found.accepts(day)) return;
    _take(day);
    final time = _timeStartingAt(s + 1);
    if (time != null && found.accepts(time)) _take(time);
  }

  void _take(_Phrase phrase) {
    for (var i = phrase.first; i <= phrase.last; i++) {
      taken[i] = true;
    }
    phrases.add(phrase);
    found.add(phrase);
  }

  bool _free(int first, int last) {
    for (var i = first; i <= last; i++) {
      if (taken[i] || tokens[i].quoted) return false;
    }
    return true;
  }

  _Phrase? _longestEndingAt(int j) {
    for (var n = 4; n >= 1; n--) {
      final i = j - n + 1;
      if (i < 0 || !_free(i, j)) continue;
      final phrase = _exact(i, j);
      if (phrase == null) continue;
      final connectors = _connectors[phrase.kind] ?? const <String>{};
      while (phrase.first > 0 &&
          _free(phrase.first - 1, phrase.first - 1) &&
          connectors.contains(tokens[phrase.first - 1].word)) {
        phrase.first--;
      }
      return phrase;
    }
    return null;
  }

  _Phrase? _timeStartingAt(int i) {
    for (var n = 4; n >= 1; n--) {
      final j = i + n - 1;
      if (j >= tokens.length || !_free(i, j)) continue;
      final phrase = _exact(i, j);
      if (phrase != null && phrase.kind == QuickAddKind.time) return phrase;
      if (n > 1 && _connectors[QuickAddKind.time]!.contains(tokens[i].word)) {
        final inner = _exact(i + 1, j);
        if (inner != null && inner.kind == QuickAddKind.time) {
          return inner..first = i;
        }
      }
    }
    return null;
  }

  /// The phrase tokens [i]..[j] make exactly, if any.
  _Phrase? _exact(int i, int j) {
    final words = [for (var k = i; k <= j; k++) tokens[k].word];
    _Phrase date(LocalDate? d) => _Phrase(QuickAddKind.date, i, j, date: d);
    _Phrase? dateOrNull(LocalDate? d) => d == null ? null : date(d);
    _Phrase time(_Time t, {_PartOfDay? part}) =>
        _Phrase(QuickAddKind.time, i, j, time: t, partOfDay: part);
    _Phrase repeat(Repeat r, {LocalDate? on, _PartOfDay? part}) =>
        _Phrase(QuickAddKind.repeat, i, j, repeat: r, date: on, partOfDay: part);

    switch (words) {
      // Dates
      case ['today']:
        return date(today);
      case ['tonight']:
        return _Phrase(
          QuickAddKind.date,
          i,
          j,
          date: today,
          partOfDay: _PartOfDay.night,
        );
      case ['tomorrow' || 'tmrw' || 'tmr']:
        return date(today.addDays(1));
      case [final day] when _weekdays.containsKey(day):
        if (i > 0 && _articles.contains(tokens[i - 1].word)) return null;
        return date(_coming(_weekdays[day]!));
      case ['this', final day] when _weekdays.containsKey(day):
        return date(_coming(_weekdays[day]!));
      case ['next', final day] when _weekdays.containsKey(day):
        return date(_nextMonday.addDays(_weekdays[day]! - 1));
      case ['next', 'week']:
        return date(_nextMonday);
      case ['next', 'month']:
        return date(LocalDate(today.year, today.month, 1).addMonths(1));
      case ['this', 'weekend']:
        return date(
          today.weekday >= 6 ? today : today.addDays(6 - today.weekday),
        );
      case ['in', final count, final unit]
          when _number.hasMatch(count) || _countWords.containsKey(count):
        return dateOrNull(_inFuture(count, unit));
      case ['the' || 'on' || 'by', final day] when _ordinal.hasMatch(day):
        return dateOrNull(_dayOfMonth(_dayOf(day)));
      case [final month, final day]
          when _months.containsKey(month) && _isDay(day):
        return dateOrNull(_monthDay(_months[month]!, _dayOf(day)));
      case [final day, final month]
          when _isDay(day) && _months.containsKey(month):
        return dateOrNull(_monthDay(_months[month]!, _dayOf(day)));
      case [final day, 'of', final month]
          when _isDay(day) && _months.containsKey(month):
        return dateOrNull(_monthDay(_months[month]!, _dayOf(day)));
      case ['the', final day, 'of', final month]
          when _ordinal.hasMatch(day) && _months.containsKey(month):
        return dateOrNull(_monthDay(_months[month]!, _dayOf(day)));
      case [final month, final day, final year]
          when _months.containsKey(month) && _isDay(day) && _year.hasMatch(year):
        return dateOrNull(
          LocalDate.tryCreate(int.parse(year), _months[month]!, _dayOf(day)),
        );
      case [final day, final month, final year]
          when _isDay(day) && _months.containsKey(month) && _year.hasMatch(year):
        return dateOrNull(
          LocalDate.tryCreate(int.parse(year), _months[month]!, _dayOf(day)),
        );
      case [final slashed] when _usDate.hasMatch(slashed):
        return dateOrNull(_us(_usDate.firstMatch(slashed)!));

      // Times
      case ['noon' || 'midday']:
        return time(const _Time(12, 0, _Meridiem.h24));
      case [final clock] when _clockWithMeridiem.hasMatch(clock):
        final m = _clockWithMeridiem.firstMatch(clock)!;
        final t = _twelveHour(m[1]!, m[2], m[3]!);
        return t == null ? null : time(t);
      case [final clock] when _clock24.hasMatch(clock):
        final t = _bareClock(clock);
        return t == null ? null : time(t);
      case [final clock, final meridiem]
          when _clockNumber.hasMatch(clock) && _meridiemWord.hasMatch(meridiem):
        final m = _clockNumber.firstMatch(clock)!;
        final t = _twelveHour(m[1]!, m[2], meridiem);
        return t == null ? null : time(t);
      case ['at' || '@', final hour] when _dayNumber.hasMatch(hour):
        final t = _bareClock(hour);
        return t == null ? null : time(t);
      case [final part] when _partsOfDay.containsKey(part):
        // Only after a date: "fri evening", not "plan a lovely evening".
        if (!_dateEndsAt(i - 1)) return null;
        return _Phrase(QuickAddKind.time, i, j, partOfDay: _partsOfDay[part]);
      case ['this', final part] when _partsOfDay.containsKey(part):
        return _Phrase(
          QuickAddKind.time,
          i,
          j,
          partOfDay: _partsOfDay[part],
          date: today,
          weakDate: true,
        );
      case ['in', 'the', final part] when _partsOfDay.containsKey(part):
        return _Phrase(QuickAddKind.time, i, j, partOfDay: _partsOfDay[part]);

      // Repeats
      case ['daily' || 'everyday'] || ['every', 'day']:
        return repeat(Repeat.daily);
      case ['weekly'] || ['every', 'week']:
        return repeat(Repeat.weekly);
      case ['monthly'] || ['every', 'month']:
        return repeat(Repeat.monthly);
      case ['yearly' || 'annually'] || ['every', 'year']:
        return repeat(Repeat.yearly);
      case ['every', final day] when _weekdays.containsKey(day):
        return repeat(Repeat.weekly, on: _coming(_weekdays[day]!));
      case ['every', final part] when _partsOfDay.containsKey(part):
        return repeat(Repeat.daily, part: _partsOfDay[part]);
    }
    return null;
  }

  /// Whether some date phrase ends at token [j].
  bool _dateEndsAt(int j) {
    for (var n = 1; n <= 4; n++) {
      final i = j - n + 1;
      if (i < 0) return false;
      if (tokens[i].quoted) return false;
      final phrase = _exact(i, j);
      if (phrase != null && phrase.kind == QuickAddKind.date) return true;
    }
    return false;
  }

  /// The next [weekday] (1 Monday to 7 Sunday), today included.
  LocalDate _coming(int weekday) =>
      today.addDays((weekday - today.weekday) % 7);

  /// The Monday that starts next week (weeks start on Monday).
  LocalDate get _nextMonday => today.addDays(8 - today.weekday);

  LocalDate? _inFuture(String countWord, String unit) {
    final count = _number.hasMatch(countWord)
        ? int.parse(countWord)
        : _countWords[countWord];
    if (count == null) return null;
    return switch (unit) {
      'day' || 'days' => today.addDays(count),
      'week' || 'weeks' || 'wk' || 'wks' => today.addDays(7 * count),
      'month' || 'months' => today.addMonths(count),
      'year' || 'years' => today.addYears(count),
      _ => null,
    };
  }

  /// The next date that is day [day] of a month, today included.
  LocalDate? _dayOfMonth(int day) {
    if (day < 1 || day > 31) return null;
    final first = LocalDate(today.year, today.month, 1);
    for (var k = 0; k <= 12; k++) {
      final month = first.addMonths(k);
      final date = LocalDate.tryCreate(month.year, month.month, day);
      if (date != null && !date.isBefore(today)) return date;
    }
    return null;
  }

  /// The next [month]/[day], today included; null if it never exists.
  LocalDate? _monthDay(int month, int day) {
    for (var year = today.year; year <= today.year + 8; year++) {
      final date = LocalDate.tryCreate(year, month, day);
      if (date != null && !date.isBefore(today)) return date;
    }
    return null;
  }

  LocalDate? _us(RegExpMatch m) {
    final month = int.parse(m[1]!);
    final day = int.parse(m[2]!);
    final yearText = m[3];
    if (yearText == null) return _monthDay(month, day);
    final year = int.parse(yearText);
    return LocalDate.tryCreate(yearText.length == 2 ? 2000 + year : year, month, day);
  }

  bool _isDay(String word) =>
      (_dayNumber.hasMatch(word) || _ordinal.hasMatch(word)) &&
      _dayOf(word) >= 1 &&
      _dayOf(word) <= 31;

  int _dayOf(String word) =>
      int.parse(RegExp(r'^\d+').firstMatch(word)![0]!);

  _Time? _twelveHour(String hourText, String? minuteText, String meridiem) {
    final hour = int.parse(hourText);
    final minute = minuteText == null ? 0 : int.parse(minuteText);
    if (hour < 1 || hour > 12 || minute > 59) return null;
    return _Time(
      hour,
      minute,
      meridiem.startsWith('a') ? _Meridiem.am : _Meridiem.pm,
    );
  }

  /// "17:30", "5:30" or (after "at") "5": 24-hour when it can only be, else unknown.
  _Time? _bareClock(String clock) {
    final m = _clockNumber.firstMatch(clock)!;
    final hour = int.parse(m[1]!);
    final minute = m[2] == null ? 0 : int.parse(m[2]!);
    if (hour > 23 || minute > 59) return null;
    final twentyFour = hour == 0 || hour > 12 || clock.startsWith('0');
    return _Time(hour, minute, twentyFour ? _Meridiem.h24 : _Meridiem.unknown);
  }

  int? _resolveTime() {
    final t = found.time;
    final part = found.partOfDay;
    if (t == null) return part == null ? null : _partOfDayMinutes[part];
    var hour = t.hour;
    switch (t.meridiem) {
      case _Meridiem.am:
        if (hour == 12) hour = 0;
      case _Meridiem.pm:
        if (hour != 12) hour += 12;
      case _Meridiem.h24:
        break;
      case _Meridiem.unknown:
        if (part == _PartOfDay.morning) {
          if (hour == 12) hour = 0;
        } else if (part != null || hour <= 6) {
          if (hour != 12) hour += 12;
        }
    }
    return hour * 60 + t.minute;
  }

  /// The text without the taken tokens, with spaces and stray punctuation tidied.
  String _title() {
    final buffer = StringBuffer();
    var cursor = 0;
    for (var i = 0; i < tokens.length; i++) {
      if (!taken[i]) continue;
      buffer.write(text.substring(cursor, tokens[i].rawStart));
      cursor = tokens[i].rawEnd;
    }
    buffer.write(text.substring(cursor));
    return buffer
        .toString()
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[\s,;:\-–—·|]+|[\s,;:\-–—·|]+$'), '');
  }

  static bool _isTag(_Token token) =>
      token.word.length > 1 && token.word.startsWith('#');

  static List<_Token> _tokenize(String text) {
    final quoted = [
      for (final m in _quotedText.allMatches(text)) (m.start, m.end),
    ];
    return [
      for (final m in RegExp(r'\S+').allMatches(text))
        () {
          var start = m.start;
          var end = m.end;
          while (start < end && _leadingPunctuation.contains(text[start])) {
            start++;
          }
          while (end > start && _trailingPunctuation.contains(text[end - 1])) {
            end--;
          }
          return _Token(
            start: start,
            end: end,
            rawStart: m.start,
            rawEnd: m.end,
            word: text.substring(start, end).toLowerCase(),
            quoted: quoted.any((q) => m.start < q.$2 && m.end > q.$1),
          );
        }(),
    ];
  }
}
