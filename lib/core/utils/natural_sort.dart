/// Natural ordering for file and title names with context-aware Chinese
/// numeral recognition and pre-tokenized key caching.
///
/// - Digit runs (ASCII `0-9` and fullwidth `０-９`) compare by numeric value,
///   so `"第2话"` / `"Chapter 2"` sorts before `"第10话"` / `"Chapter 10"`.
/// - Chinese numerals (`零〇一二两兩三四五六七八九十百千万萬`) compare numerically
///   when adjacent to counting affixes (`"第二卷" < "第十卷"`, `"卷二" < "卷十"`),
///   while ordinary CJK title words containing numerals remain plain text.
library;

/// Compares two names in natural order. Deterministic for distinct strings.
int naturalCompare(String a, String b) =>
    NaturalKey(a).compareTo(NaturalKey(b));

/// Returns [items] sorted naturally by [nameOf], tokenizing each name once.
List<T> sortedNaturally<T>(Iterable<T> items, String Function(T) nameOf) {
  final keyed = [for (final item in items) (NaturalKey(nameOf(item)), item)];
  keyed.sort((x, y) => x.$1.compareTo(y.$1));
  return [for (final entry in keyed) entry.$2];
}

/// A pre-tokenized name that is cheap to compare repeatedly during `List.sort`.
class NaturalKey implements Comparable<NaturalKey> {
  NaturalKey(this.source) : _tokens = _tokenize(source);

  final String source;
  final List<_Token> _tokens;

  @override
  int compareTo(NaturalKey other) {
    final a = _tokens;
    final b = other._tokens;
    final shared = a.length < b.length ? a.length : b.length;
    for (var i = 0; i < shared; i++) {
      final c = a[i].compareTo(b[i]);
      if (c != 0) return c;
    }
    if (a.length != b.length) return a.length - b.length;
    final lowerCmp = source.toLowerCase().compareTo(other.source.toLowerCase());
    if (lowerCmp != 0) return lowerCmp;
    return source.compareTo(other.source);
  }
}

class _Token {
  const _Token.text(this.text)
      : digits = null,
        rawLength = 0;

  const _Token.number(String this.digits, this.rawLength) : text = '';

  /// Lower-cased text, or `''` for a number token.
  final String text;

  /// Canonical decimal digits without leading zeros, or `null` for text.
  final String? digits;

  /// Original character span length for deterministic tie-breaking (`02` vs `2`).
  final int rawLength;

  int compareTo(_Token other) {
    final mine = digits;
    final theirs = other.digits;
    if (mine != null && theirs != null) {
      if (mine.length != theirs.length) return mine.length - theirs.length;
      final cmp = mine.compareTo(theirs);
      if (cmp != 0) return cmp;
      return rawLength.compareTo(other.rawLength);
    }
    if (mine != null) return -1;
    if (theirs != null) return 1;
    return text.compareTo(other.text);
  }
}

const _zero = 0x30;
const _nine = 0x39;
const _fullWidthZero = 0xFF10;
const _fullWidthNine = 0xFF19;

const _chineseDigits = <String, int>{
  '零': 0,
  '〇': 0,
  '一': 1,
  '二': 2,
  '两': 2,
  '兩': 2,
  '三': 3,
  '四': 4,
  '五': 5,
  '六': 6,
  '七': 7,
  '八': 8,
  '九': 9,
};

const _chineseUnits = <String, int>{
  '十': 10,
  '百': 100,
  '千': 1000,
  '万': 10000,
  '萬': 10000,
};

/// A Chinese numeral run counts as a number only right after one of these...
const _countPrefixes = '第卷册冊季部篇';

/// ...or right before one of these.
const _countSuffixes = '卷章回集话話部册冊期季篇节節幕页頁';

bool _isChineseNumeral(String ch) =>
    _chineseDigits.containsKey(ch) || _chineseUnits.containsKey(ch);

int? _asciiOrFullwidthDigit(int unit) {
  if (unit >= _zero && unit <= _nine) return unit - _zero;
  if (unit >= _fullWidthZero && unit <= _fullWidthNine) {
    return unit - _fullWidthZero;
  }
  return null;
}

String _stripLeadingZeros(String digits) {
  var i = 0;
  while (i < digits.length - 1 && digits.codeUnitAt(i) == _zero) {
    i++;
  }
  return i == 0 ? digits : digits.substring(i);
}

List<_Token> _tokenize(String source) {
  final s = source.toLowerCase();
  final tokens = <_Token>[];
  final text = StringBuffer();

  void flushText() {
    if (text.isNotEmpty) {
      tokens.add(_Token.text(text.toString()));
      text.clear();
    }
  }

  var i = 0;
  while (i < s.length) {
    final unit = s.codeUnitAt(i);
    if (_asciiOrFullwidthDigit(unit) != null) {
      final start = i;
      final digits = StringBuffer();
      while (i < s.length) {
        final d = _asciiOrFullwidthDigit(s.codeUnitAt(i));
        if (d == null) break;
        digits.write(d);
        i++;
      }
      flushText();
      tokens.add(
        _Token.number(_stripLeadingZeros(digits.toString()), i - start),
      );
      continue;
    }
    if (_isChineseNumeral(s[i])) {
      var end = i;
      while (end < s.length && _isChineseNumeral(s[end])) {
        end++;
      }
      final counted = (i > 0 && _countPrefixes.contains(s[i - 1])) ||
          (end < s.length && _countSuffixes.contains(s[end]));
      final value = counted ? parseChineseNumber(s.substring(i, end)) : null;
      if (value != null) {
        flushText();
        tokens.add(_Token.number(value.toString(), end - i));
      } else {
        text.write(s.substring(i, end));
      }
      i = end;
      continue;
    }
    text.writeCharCode(unit);
    i++;
  }
  flushText();
  return tokens;
}

/// Parses a run of Chinese numeral characters such as `"十二"`, `"一百零五"`,
/// or `"二〇二四"`. Returns `null` when [s] is empty or contains non-numerals.
int? parseChineseNumber(String s) {
  if (s.isEmpty) return null;
  final hasUnit = s.split('').any(_chineseUnits.containsKey);
  if (!hasUnit) {
    var value = 0;
    for (final ch in s.split('')) {
      final d = _chineseDigits[ch];
      if (d == null) return null;
      value = value * 10 + d;
      if (value > 0x7FFFFFFFFFFF) return null;
    }
    return value;
  }
  var total = 0;
  var section = 0;
  var digit = 0;
  var hasDigit = false;
  for (final ch in s.split('')) {
    final d = _chineseDigits[ch];
    if (d != null) {
      digit = d;
      hasDigit = true;
      continue;
    }
    final unit = _chineseUnits[ch];
    if (unit == null) return null;
    if (unit == 10000) {
      section += digit;
      if (section == 0) section = 1;
      total += section * unit;
      section = 0;
    } else {
      // "十" on its own means 10, "百" means 100.
      section += (hasDigit ? digit : 1) * unit;
    }
    digit = 0;
    hasDigit = false;
  }
  return total + section + digit;
}
