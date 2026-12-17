import 'package:flutter/material.dart';

enum TajwidRuleId {
  ghunnah,
  ikhfa,
  idghamBighunnah,
  idghamBilaghunnah,
  iqlab,
  mimSukun,
  qalqalah,
  madPanjang,
}

class TajwidSegment {
  final String text;
  final TajwidRuleId? rule;

  const TajwidSegment({
    required this.text,
    this.rule,
  });
}

class TajwidLegendItem {
  final TajwidRuleId id;
  final String label;
  final Color color;
  final Color badgeBg;
  final Color badgeText;
  final String summary;
  final String sampleArabic;

  const TajwidLegendItem({
    required this.id,
    required this.label,
    required this.color,
    required this.badgeBg,
    required this.badgeText,
    required this.summary,
    required this.sampleArabic,
  });
}

const String kQuranFontFamily = 'LPMQIsepMisbah';

const List<TajwidLegendItem> kTajwidLegendItems = [
  TajwidLegendItem(
    id: TajwidRuleId.ghunnah,
    label: 'Ghunnah',
    color: Color(0xFF16A34A),
    badgeBg: Color(0xFFDCFCE7),
    badgeText: Color(0xFF15803D),
    summary: 'Dengung 2 harakat pada Nun (نّ) atau Mim (مّ) bertasydid.',
    sampleArabic: 'إِنَّ • ثُمَّ',
  ),
  TajwidLegendItem(
    id: TajwidRuleId.ikhfa,
    label: 'Ikhfa Haqiqi',
    color: Color(0xFFDC2626),
    badgeBg: Color(0xFFFEE2E2),
    badgeText: Color(0xFFB91C1C),
    summary: 'Samar mendengung saat Nun Sukun / Tanwin bertemu 15 huruf ikhfa.',
    sampleArabic: 'مُنْفَكِّيْنَ • مِنْ سِجِّيْلٍ',
  ),
  TajwidLegendItem(
    id: TajwidRuleId.idghamBighunnah,
    label: 'Idgham Bighunnah',
    color: Color(0xFFDB2777),
    badgeBg: Color(0xFFFCE7F3),
    badgeText: Color(0xFFBE185D),
    summary:
        'Melebur disertai dengung saat Nun Sukun / Tanwin bertemu ي ن م و lintas kata.',
    sampleArabic: 'رَسُوْلٌ مِّنَ • مَالًا وَّ',
  ),
  TajwidLegendItem(
    id: TajwidRuleId.idghamBilaghunnah,
    label: 'Idgham Bilaghunnah',
    color: Color(0xFF0D9488),
    badgeBg: Color(0xFFCCFBF1),
    badgeText: Color(0xFF0F766E),
    summary:
        'Melebur tanpa dengung saat Nun Sukun / Tanwin bertemu ل atau ر lintas kata.',
    sampleArabic: 'وَيْلٌ لِّكُلِّ • مِنْ رَّبِّ',
  ),
  TajwidLegendItem(
    id: TajwidRuleId.iqlab,
    label: 'Iqlab',
    color: Color(0xFF0284C7),
    badgeBg: Color(0xFFE0F2FE),
    badgeText: Color(0xFF0369A1),
    summary: 'Bunyi Nun Sukun / Tanwin berubah menjadi Mim (tanda mim kecil) ketika bertemu ب.',
    sampleArabic: 'مِنْۢ بَعْدِ',
  ),
  TajwidLegendItem(
    id: TajwidRuleId.mimSukun,
    label: 'Hukum Mim Sukun',
    color: Color(0xFFD97706),
    badgeBg: Color(0xFFFEF3C7),
    badgeText: Color(0xFFB45309),
    summary:
        'Ikhfa Syafawi (مْ + ب) dan Idgham Mimi (مْ + م) disertai dengung.',
    sampleArabic: 'تَرْمِيْهِمْ بِ • عَلَيْهِمْ مُّ',
  ),
  TajwidLegendItem(
    id: TajwidRuleId.qalqalah,
    label: 'Qalqalah',
    color: Color(0xFF4F46E5),
    badgeBg: Color(0xFFE0E7FF),
    badgeText: Color(0xFF4338CA),
    summary: 'Pantulan suara pada huruf ق ط ب ج د sukun atau saat waqaf.',
    sampleArabic: 'لَمْ يَلِدْ • أَحَدٌ',
  ),
  TajwidLegendItem(
    id: TajwidRuleId.madPanjang,
    label: 'Mad Panjang (4–6 H)',
    color: Color(0xFF9333EA),
    badgeBg: Color(0xFFF3E8FF),
    badgeText: Color(0xFF7E22CE),
    summary: 'Bacaan mad lebih dari 2 harakat bertanda layar / gelombang di atas huruf mad.',
    sampleArabic: 'جَاۤءَ • وَمَآ',
  ),
];

Color colorForTajwidRule(TajwidRuleId rule) {
  switch (rule) {
    case TajwidRuleId.ghunnah:
      return const Color(0xFF16A34A);
    case TajwidRuleId.ikhfa:
      return const Color(0xFFDC2626);
    case TajwidRuleId.idghamBighunnah:
      return const Color(0xFFDB2777);
    case TajwidRuleId.idghamBilaghunnah:
      return const Color(0xFF0D9488);
    case TajwidRuleId.iqlab:
      return const Color(0xFF0284C7);
    case TajwidRuleId.mimSukun:
      return const Color(0xFFD97706);
    case TajwidRuleId.qalqalah:
      return const Color(0xFF4F46E5);
    case TajwidRuleId.madPanjang:
      return const Color(0xFF9333EA);
  }
}

TextStyle quranArabicTextStyle({
  required double fontSize,
  Color color = const Color(0xFF0F172A),
  double height = 2.15,
}) {
  return TextStyle(
    fontFamily: kQuranFontFamily,
    fontFamilyFallback: const ['Amiri', 'Noto Naskh Arabic', 'serif'],
    fontSize: fontSize,
    height: height,
    color: color,
  );
}

TextSpan buildTajwidTextSpan({
  required String arabicText,
  required TextStyle baseStyle,
  required bool showTajwid,
}) {
  if (!showTajwid || arabicText.isEmpty) {
    return TextSpan(text: arabicText, style: baseStyle);
  }

  final segments = tokenizeTajwid(arabicText);
  return TextSpan(
    style: baseStyle,
    children: [
      for (final segment in segments)
        TextSpan(
          text: segment.text,
          style: segment.rule == null
              ? null
              : TextStyle(color: colorForTajwidRule(segment.rule!)),
        ),
    ],
  );
}

enum _TokenKind { letter, space, waqaf, other }

class _ArabicToken {
  final String text;
  final int baseCode;
  final _TokenKind kind;
  final bool hasFathatain;
  final bool hasAnyTanwin;
  final bool hasSukun;
  final bool hasTasydid;
  final bool hasVowelMark;
  final bool hasMaddah;
  final bool hasIqlabMim;
  final bool isSilentZero;

  const _ArabicToken({
    required this.text,
    required this.baseCode,
    required this.kind,
    this.hasFathatain = false,
    this.hasAnyTanwin = false,
    this.hasSukun = false,
    this.hasTasydid = false,
    this.hasVowelMark = false,
    this.hasMaddah = false,
    this.hasIqlabMim = false,
    this.isSilentZero = false,
  });
}

class _NextLetterMatch {
  final int index;
  final int baseCode;
  final bool crossedSpace;
  final int? carrierIndex;

  const _NextLetterMatch({
    required this.index,
    required this.baseCode,
    required this.crossedSpace,
    this.carrierIndex,
  });
}

const int _alif = 0x0627;
const int _ba = 0x0628;
const int _alifMaqsurah = 0x0649;
const int _mim = 0x0645;
const int _nun = 0x0646;

const Set<int> _idghamBighunnahLetters = {0x064A, 0x0646, 0x0645, 0x0648};
const Set<int> _idghamBilaghunnahLetters = {0x0644, 0x0631};
const Set<int> _ikhfaLetters = {
  0x062A,
  0x062B,
  0x062C,
  0x062F,
  0x0630,
  0x0632,
  0x0633,
  0x0634,
  0x0635,
  0x0636,
  0x0637,
  0x0638,
  0x0641,
  0x0642,
  0x0643,
};
const Set<int> _qalqalahLetters = {0x0642, 0x0637, 0x0628, 0x062C, 0x062F};

// Strong pause waqaf markers stop cross-word assimilation; LAA waqaf (0x06D9) continues.
const Set<int> _breakingWaqafChars = {
  0x06D6,
  0x06D7,
  0x06D8,
  0x06DA,
  0x06DB,
  0x06DC,
  0x06E8,
  0x06E9,
  0x08D6,
};

bool _isArabicBaseLetter(int cp) {
  if (cp == 0x0671) return true;
  return cp >= 0x0621 && cp <= 0x064A;
}

bool _isLetterDiacritic(int cp) {
  if (cp >= 0x0610 && cp <= 0x061A) return true;
  if (cp >= 0x064B && cp <= 0x065F) return true;
  if (cp == 0x0670) return true;
  if (cp >= 0x06DF && cp <= 0x06E7) return true;
  return cp >= 0x06EA && cp <= 0x06ED;
}

bool _isWaqafOrAnnotation(int cp) {
  if (cp >= 0x06D4 && cp <= 0x06DE) return true;
  if (cp == 0x06E8 || cp == 0x06E9) return true;
  return cp >= 0x08D4 && cp <= 0x08FF;
}

List<_ArabicToken> _tokenizeArabicClusters(String arabicText) {
  final tokens = <_ArabicToken>[];
  final length = arabicText.length;
  var index = 0;

  while (index < length) {
    final code = arabicText.codeUnitAt(index);

    if (code == 0x0020 || code == 0x0009 || code == 0x000A) {
      var end = index + 1;
      while (end < length) {
        final nextCode = arabicText.codeUnitAt(end);
        if (nextCode != 0x0020 && nextCode != 0x0009 && nextCode != 0x000A) {
          break;
        }
        end += 1;
      }
      tokens.add(_ArabicToken(
        text: arabicText.substring(index, end),
        baseCode: code,
        kind: _TokenKind.space,
      ));
      index = end;
      continue;
    }

    if (_isArabicBaseLetter(code)) {
      var end = index + 1;
      var hasFathatain = false;
      var hasAnyTanwin = false;
      var hasSukun = false;
      var hasTasydid = false;
      var hasVowelMark = false;
      var hasMaddah = code == 0x0622;
      var hasIqlabMim = false;
      var isSilentZero = false;

      while (end < length) {
        final mark = arabicText.codeUnitAt(end);
        if (!_isLetterDiacritic(mark)) break;

        if (mark == 0x064B) {
          hasFathatain = true;
          hasAnyTanwin = true;
          hasVowelMark = true;
        } else if (mark == 0x064C || mark == 0x064D) {
          hasAnyTanwin = true;
          hasVowelMark = true;
        } else if (mark == 0x064E ||
            mark == 0x064F ||
            mark == 0x0650 ||
            mark == 0x0654 ||
            mark == 0x0655 ||
            mark == 0x0656 ||
            mark == 0x0657 ||
            mark == 0x0670) {
          hasVowelMark = true;
        } else if (mark == 0x0652 || mark == 0x06E1) {
          hasSukun = true;
        } else if (mark == 0x0651) {
          hasTasydid = true;
        } else if (mark == 0x0653 || mark == 0x06E4) {
          hasMaddah = true;
        } else if (mark == 0x06E2 || mark == 0x06ED) {
          hasIqlabMim = true;
        } else if (mark == 0x06DF || mark == 0x06E0) {
          isSilentZero = true;
        }

        end += 1;
      }

      tokens.add(_ArabicToken(
        text: arabicText.substring(index, end),
        baseCode: code,
        kind: _TokenKind.letter,
        hasFathatain: hasFathatain,
        hasAnyTanwin: hasAnyTanwin,
        hasSukun: hasSukun,
        hasTasydid: hasTasydid,
        hasVowelMark: hasVowelMark,
        hasMaddah: hasMaddah,
        hasIqlabMim: hasIqlabMim,
        isSilentZero: isSilentZero,
      ));
      index = end;
      continue;
    }

    tokens.add(_ArabicToken(
      text: arabicText.substring(index, index + 1),
      baseCode: code,
      kind: _isWaqafOrAnnotation(code) ? _TokenKind.waqaf : _TokenKind.other,
    ));
    index += 1;
  }

  return tokens;
}

bool _isSilentFathatainCarrier(_ArabicToken token) {
  return token.kind == _TokenKind.letter &&
      (token.baseCode == _alif || token.baseCode == _alifMaqsurah) &&
      !token.hasVowelMark &&
      !token.hasSukun &&
      !token.hasTasydid &&
      !token.hasMaddah;
}

_NextLetterMatch? _findNextPhoneticLetter(
  List<_ArabicToken> tokens,
  int fromIndex,
) {
  final source = tokens[fromIndex];
  var scan = fromIndex + 1;
  var crossedSpace = false;
  int? carrierIndex;

  if (source.hasFathatain &&
      scan < tokens.length &&
      _isSilentFathatainCarrier(tokens[scan])) {
    carrierIndex = scan;
    scan += 1;
  }

  while (scan < tokens.length) {
    final candidate = tokens[scan];

    if (candidate.kind == _TokenKind.space) {
      crossedSpace = true;
      scan += 1;
      continue;
    }

    if (candidate.kind == _TokenKind.waqaf) {
      if (_breakingWaqafChars.contains(candidate.baseCode)) {
        return null;
      }
      scan += 1;
      continue;
    }

    if (candidate.kind == _TokenKind.letter) {
      return _NextLetterMatch(
        index: scan,
        baseCode: candidate.baseCode,
        crossedSpace: crossedSpace,
        carrierIndex: carrierIndex,
      );
    }

    if (candidate.baseCode == 0x06E8) {
      return null;
    }

    scan += 1;
  }

  return null;
}

int _findFinalSpokenLetterIndex(List<_ArabicToken> tokens) {
  for (var i = tokens.length - 1; i >= 0; i -= 1) {
    final token = tokens[i];
    if (token.kind == _TokenKind.letter && !token.isSilentZero) {
      return i;
    }
  }
  return -1;
}

List<TajwidSegment> tokenizeTajwid(String arabicText) {
  if (arabicText.isEmpty) {
    return const [];
  }

  final tokens = _tokenizeArabicClusters(arabicText);
  final rules = List<TajwidRuleId?>.filled(tokens.length, null);
  final finalLetterIndex = _findFinalSpokenLetterIndex(tokens);

  for (var i = 0; i < tokens.length; i += 1) {
    final token = tokens[i];
    if (token.kind != _TokenKind.letter || token.isSilentZero) {
      continue;
    }

    if (rules[i] != null) {
      continue;
    }

    if (token.hasMaddah) {
      rules[i] = TajwidRuleId.madPanjang;
      continue;
    }

    final isNunSukun =
        token.baseCode == _nun && token.hasSukun && !token.hasTasydid;

    if (isNunSukun || token.hasAnyTanwin) {
      final next = _findNextPhoneticLetter(tokens, i);
      final nextCode = next?.baseCode;
      final carrierIndex = next?.carrierIndex;

      if (token.hasIqlabMim || nextCode == _ba) {
        rules[i] = TajwidRuleId.iqlab;
        if (carrierIndex != null && !tokens[carrierIndex].hasMaddah) {
          rules[carrierIndex] = TajwidRuleId.iqlab;
        }
        continue;
      }

      if (next != null && next.crossedSpace) {
        if (_idghamBighunnahLetters.contains(next.baseCode)) {
          rules[i] = TajwidRuleId.idghamBighunnah;
          if (carrierIndex != null && !tokens[carrierIndex].hasMaddah) {
            rules[carrierIndex] = TajwidRuleId.idghamBighunnah;
          }
          if (!tokens[next.index].hasMaddah) {
            rules[next.index] = TajwidRuleId.idghamBighunnah;
          }
          continue;
        }

        if (_idghamBilaghunnahLetters.contains(next.baseCode)) {
          rules[i] = TajwidRuleId.idghamBilaghunnah;
          if (carrierIndex != null && !tokens[carrierIndex].hasMaddah) {
            rules[carrierIndex] = TajwidRuleId.idghamBilaghunnah;
          }
          if (!tokens[next.index].hasMaddah) {
            rules[next.index] = TajwidRuleId.idghamBilaghunnah;
          }
          continue;
        }
      }

      if (nextCode != null && _ikhfaLetters.contains(nextCode)) {
        rules[i] = TajwidRuleId.ikhfa;
        if (carrierIndex != null && !tokens[carrierIndex].hasMaddah) {
          rules[carrierIndex] = TajwidRuleId.ikhfa;
        }
        continue;
      }
    }

    final isMimSukun =
        token.baseCode == _mim && token.hasSukun && !token.hasTasydid;

    if (isMimSukun) {
      final next = _findNextPhoneticLetter(tokens, i);
      if (next != null) {
        if (next.baseCode == _ba) {
          rules[i] = TajwidRuleId.mimSukun;
          continue;
        }

        if (next.baseCode == _mim) {
          rules[i] = TajwidRuleId.mimSukun;
          if (!tokens[next.index].hasMaddah) {
            rules[next.index] = TajwidRuleId.mimSukun;
          }
          continue;
        }
      }
    }

    if ((token.baseCode == _nun || token.baseCode == _mim) &&
        token.hasTasydid) {
      rules[i] = TajwidRuleId.ghunnah;
      continue;
    }

    if (_qalqalahLetters.contains(token.baseCode)) {
      final isSugra = token.hasSukun && !token.hasTasydid;
      final isKubraAtAyahEnd = i == finalLetterIndex;
      if (isSugra || isKubraAtAyahEnd) {
        rules[i] = TajwidRuleId.qalqalah;
      }
    }
  }

  final segments = <TajwidSegment>[];
  StringBuffer? buffer;
  TajwidRuleId? currentRule;

  for (var i = 0; i < tokens.length; i += 1) {
    final tokenText = tokens[i].text;
    final rule = rules[i];

    if (buffer != null && currentRule == rule) {
      buffer.write(tokenText);
    } else {
      if (buffer != null) {
        segments.add(TajwidSegment(text: buffer.toString(), rule: currentRule));
      }
      buffer = StringBuffer(tokenText);
      currentRule = rule;
    }
  }

  if (buffer != null) {
    segments.add(TajwidSegment(text: buffer.toString(), rule: currentRule));
  }

  return segments;
}
