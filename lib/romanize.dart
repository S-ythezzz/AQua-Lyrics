/// Pronunciation for Japanese kana and Korean Hangul.
///
/// Returns null when there is nothing to romanize or when the line needs a
/// dictionary (kanji, hanzi). A missing line is better than a wrong one.
String? romanize(String text) {
  if (RegExp(r'[㐀-鿿]').hasMatch(text)) return null;
  if (RegExp(r'[가-힣]').hasMatch(text)) return _korean(text);
  if (RegExp(r'[ぁ-ヿ]').hasMatch(text)) return _kana(text);
  return null;
}

final _kanji = RegExp(r'[\u3400-\u9fff]');
final _kanaChars = RegExp(r'[\u3041-\u30ff]');
final _hangul = RegExp(r'[\uac00-\ud7a3]');

/// Pronunciation for a whole song, one entry per line.
///
/// Kana anywhere in the song means it is Japanese, so its kanji lines are read
/// with [japaneseWords], which splits a line into words written in kana.
/// Without kana, hanzi may be Chinese and gets no Japanese reading.
List<String?> romanizeLines(
  List<String> lines, [
  List<String> Function(String line)? japaneseWords,
]) {
  final japanese = lines.any(_kanaChars.hasMatch);
  return [
    for (final text in lines)
      if (japanese &&
          japaneseWords != null &&
          !_hangul.hasMatch(text) &&
          (_kanji.hasMatch(text) || _kanaChars.hasMatch(text)))
        _fromWords(japaneseWords(text))
      else
        romanize(text),
  ];
}

/// Reads a Japanese name, such as a song title, in romaji.
String? readJapanese(
  String text, [
  List<String> Function(String line)? japaneseWords,
]) => japaneseWords == null ? romanize(text) : _fromWords(japaneseWords(text));

String? _fromWords(List<String> words) {
  final roman = words.map(_kana).join(' ');
  // A kanji the dictionary does not know: show nothing rather than half.
  return roman.isEmpty || _kanji.hasMatch(roman) ? null : roman;
}

const _initials = [
  'g', 'kk', 'n', 'd', 'tt', 'r', 'm', 'b', 'pp', 's', //
  'ss', '', 'j', 'jj', 'ch', 'k', 't', 'p', 'h',
];
const _medials = [
  'a', 'ae', 'ya', 'yae', 'eo', 'e', 'yeo', 'ye', 'o', 'wa', 'wae', //
  'oe', 'yo', 'u', 'wo', 'we', 'wi', 'yu', 'eu', 'ui', 'i',
];
const _finals = [
  '', 'k', 'k', 'k', 'n', 'n', 'n', 't', 'l', 'k', 'm', 'l', 'l', 'l', //
  'p', 'l', 'm', 'p', 'p', 't', 't', 'ng', 't', 't', 'k', 't', 'p', 't',
];

/// Final consonant followed by a vowel: (stays, moves to the next syllable).
const _liaison = {
  1: ('', 'g'),
  2: ('', 'kk'),
  3: ('k', 's'),
  4: ('', 'n'),
  5: ('n', 'j'),
  6: ('', 'n'),
  7: ('', 'd'),
  8: ('', 'r'),
  9: ('l', 'g'),
  10: ('l', 'm'),
  11: ('l', 'b'),
  15: ('', 'r'),
  16: ('', 'm'),
  17: ('', 'b'),
  18: ('p', 's'),
  19: ('', 's'),
  20: ('', 'ss'),
  22: ('', 'j'),
  23: ('', 'ch'),
  24: ('', 'k'),
  25: ('', 't'),
  26: ('', 'p'),
  27: ('', ''),
};

String _korean(String text) {
  final out = StringBuffer();
  final units = text.runes.toList();
  String? carried;
  for (var i = 0; i < units.length; i++) {
    final code = units[i] - 0xac00;
    if (code < 0 || code > 11171) {
      out.writeCharCode(units[i]);
      continue;
    }
    out.write(carried ?? _initials[code ~/ 588]);
    carried = null;
    out.write(_medials[(code % 588) ~/ 28]);

    final last = code % 28;
    final next = i + 1 < units.length ? units[i + 1] - 0xac00 : -1;
    final vowelNext = next >= 0 && next <= 11171 && next ~/ 588 == 11;
    final link = vowelNext ? _liaison[last] : null;
    if (link != null) {
      out.write(link.$1);
      carried = link.$2;
    } else {
      out.write(_finals[last]);
    }
  }
  return out.toString();
}

const _table = {
  'あ': 'a',
  'い': 'i',
  'う': 'u',
  'え': 'e',
  'お': 'o',
  'か': 'ka',
  'き': 'ki',
  'く': 'ku',
  'け': 'ke',
  'こ': 'ko',
  'さ': 'sa',
  'し': 'shi',
  'す': 'su',
  'せ': 'se',
  'そ': 'so',
  'た': 'ta',
  'ち': 'chi',
  'つ': 'tsu',
  'て': 'te',
  'と': 'to',
  'な': 'na',
  'に': 'ni',
  'ぬ': 'nu',
  'ね': 'ne',
  'の': 'no',
  'は': 'ha',
  'ひ': 'hi',
  'ふ': 'fu',
  'へ': 'he',
  'ほ': 'ho',
  'ま': 'ma',
  'み': 'mi',
  'む': 'mu',
  'め': 'me',
  'も': 'mo',
  'や': 'ya',
  'ゆ': 'yu',
  'よ': 'yo',
  'ら': 'ra',
  'り': 'ri',
  'る': 'ru',
  'れ': 're',
  'ろ': 'ro',
  'わ': 'wa',
  'ゐ': 'i',
  'ゑ': 'e',
  'を': 'o',
  'ん': 'n',
  'が': 'ga',
  'ぎ': 'gi',
  'ぐ': 'gu',
  'げ': 'ge',
  'ご': 'go',
  'ざ': 'za',
  'じ': 'ji',
  'ず': 'zu',
  'ぜ': 'ze',
  'ぞ': 'zo',
  'だ': 'da',
  'ぢ': 'ji',
  'づ': 'zu',
  'で': 'de',
  'ど': 'do',
  'ば': 'ba',
  'び': 'bi',
  'ぶ': 'bu',
  'べ': 'be',
  'ぼ': 'bo',
  'ぱ': 'pa',
  'ぴ': 'pi',
  'ぷ': 'pu',
  'ぺ': 'pe',
  'ぽ': 'po',
  'ぁ': 'a',
  'ぃ': 'i',
  'ぅ': 'u',
  'ぇ': 'e',
  'ぉ': 'o',
  'ゔ': 'vu',
};
const _smallY = {'ゃ': 'ya', 'ゅ': 'yu', 'ょ': 'yo'};
const _smallVowel = {'ぁ': 'a', 'ぃ': 'i', 'ぅ': 'u', 'ぇ': 'e', 'ぉ': 'o'};

String _kana(String text) {
  // Katakana sits 0x60 above hiragana.
  final chars = text.runes
      .map(
        (r) => String.fromCharCode(r >= 0x30a1 && r <= 0x30f4 ? r - 0x60 : r),
      )
      .toList();
  var out = '';
  var doubled = false;
  for (var i = 0; i < chars.length; i++) {
    final c = chars[i];
    if (c == 'っ') {
      doubled = true;
      continue;
    }
    if (c == 'ー') {
      if (out.isNotEmpty) out += out[out.length - 1];
      continue;
    }
    var sound = _table[c];
    if (sound == null) {
      out += c;
      doubled = false;
      continue;
    }
    final next = i + 1 < chars.length ? chars[i + 1] : '';
    final y = _smallY[next];
    final v = _smallVowel[next];
    if (y != null && sound.length > 1 && sound.endsWith('i')) {
      final stem = sound.substring(0, sound.length - 1);
      // sha, cha, ja drop the y.
      sound = const ['sh', 'ch', 'j'].contains(stem)
          ? '$stem${y.substring(1)}'
          : '$stem$y';
      i++;
    } else if (v != null && sound.length > 1) {
      // Foreign sounds such as ファ (fa) and ティ (ti).
      sound = '${sound.substring(0, sound.length - 1)}$v';
      i++;
    }
    if (doubled) {
      sound = (sound.startsWith('ch') ? 't' : sound[0]) + sound;
      doubled = false;
    }
    out += sound;
  }
  return out;
}
