import 'dart:convert';

import 'package:anymex/database/kv_helper.dart';
import 'package:http/http.dart' as http;

const String kTranslateToLangKey = 'translate_to_lang';
const String kAutoTranslateDescriptionsKey = 'auto_translate_descriptions';
const String kAutoTranslateMediaKey = 'auto_translate_media';
const String kAutoTranslateCharacterBioKey = 'auto_translate_character_bio';
const String kAutoTranslateProfileBioKey = 'auto_translate_profile_bio';
const String kAutoTranslateCommentsKey = 'auto_translate_comments';

/// Full list of Google Translate supported languages (code -> display name).
const Map<String, String> kGoogleTranslateLanguages = {
  'af': 'Afrikaans',
  'sq': 'Albanian',
  'am': 'Amharic',
  'ar': 'Arabic',
  'hy': 'Armenian',
  'as': 'Assamese',
  'ay': 'Aymara',
  'az': 'Azerbaijani',
  'bm': 'Bambara',
  'eu': 'Basque',
  'be': 'Belarusian',
  'bn': 'Bengali',
  'bho': 'Bhojpuri',
  'bs': 'Bosnian',
  'bg': 'Bulgarian',
  'ca': 'Catalan',
  'ceb': 'Cebuano',
  'ny': 'Chichewa',
  'zh-CN': 'Chinese (Simplified)',
  'zh-TW': 'Chinese (Traditional)',
  'co': 'Corsican',
  'hr': 'Croatian',
  'cs': 'Czech',
  'da': 'Danish',
  'dv': 'Dhivehi',
  'doi': 'Dogri',
  'nl': 'Dutch',
  'en': 'English',
  'eo': 'Esperanto',
  'et': 'Estonian',
  'ee': 'Ewe',
  'tl': 'Filipino',
  'fi': 'Finnish',
  'fr': 'French',
  'fy': 'Frisian',
  'gl': 'Galician',
  'ka': 'Georgian',
  'de': 'German',
  'el': 'Greek',
  'gn': 'Guarani',
  'gu': 'Gujarati',
  'ht': 'Haitian Creole',
  'ha': 'Hausa',
  'haw': 'Hawaiian',
  'iw': 'Hebrew',
  'hi': 'Hindi',
  'hmn': 'Hmong',
  'hu': 'Hungarian',
  'is': 'Icelandic',
  'ig': 'Igbo',
  'ilo': 'Ilocano',
  'id': 'Indonesian',
  'ga': 'Irish',
  'it': 'Italian',
  'ja': 'Japanese',
  'jw': 'Javanese',
  'kn': 'Kannada',
  'kk': 'Kazakh',
  'km': 'Khmer',
  'rw': 'Kinyarwanda',
  'gom': 'Konkani',
  'ko': 'Korean',
  'kri': 'Krio',
  'ku': 'Kurdish (Kurmanji)',
  'ckb': 'Kurdish (Sorani)',
  'ky': 'Kyrgyz',
  'lo': 'Lao',
  'la': 'Latin',
  'lv': 'Latvian',
  'ln': 'Lingala',
  'lt': 'Lithuanian',
  'lg': 'Luganda',
  'lb': 'Luxembourgish',
  'mk': 'Macedonian',
  'mai': 'Maithili',
  'mg': 'Malagasy',
  'ms': 'Malay',
  'ml': 'Malayalam',
  'mt': 'Maltese',
  'mi': 'Maori',
  'mr': 'Marathi',
  'mni-Mtei': 'Meiteilon (Manipuri)',
  'lus': 'Mizo',
  'mn': 'Mongolian',
  'my': 'Myanmar (Burmese)',
  'ne': 'Nepali',
  'no': 'Norwegian',
  'or': 'Odia (Oriya)',
  'om': 'Oromo',
  'ps': 'Pashto',
  'fa': 'Persian',
  'pl': 'Polish',
  'pt': 'Portuguese',
  'pa': 'Punjabi',
  'qu': 'Quechua',
  'ro': 'Romanian',
  'ru': 'Russian',
  'sm': 'Samoan',
  'sa': 'Sanskrit',
  'gd': 'Scots Gaelic',
  'nso': 'Sepedi',
  'sr': 'Serbian',
  'st': 'Sesotho',
  'sn': 'Shona',
  'sd': 'Sindhi',
  'si': 'Sinhala',
  'sk': 'Slovak',
  'sl': 'Slovenian',
  'so': 'Somali',
  'es': 'Spanish',
  'su': 'Sundanese',
  'sw': 'Swahili',
  'sv': 'Swedish',
  'tg': 'Tajik',
  'ta': 'Tamil',
  'tt': 'Tatar',
  'te': 'Telugu',
  'th': 'Thai',
  'ti': 'Tigrinya',
  'ts': 'Tsonga',
  'tr': 'Turkish',
  'tk': 'Turkmen',
  'ak': 'Twi',
  'uk': 'Ukrainian',
  'ur': 'Urdu',
  'ug': 'Uyghur',
  'uz': 'Uzbek',
  'vi': 'Vietnamese',
  'cy': 'Welsh',
  'xh': 'Xhosa',
  'yi': 'Yiddish',
  'yo': 'Yoruba',
  'zu': 'Zulu',
};

class TranslationService {
  TranslationService._();
  static final TranslationService instance = TranslationService._();

  static const _endpoint = 'https://translate.googleapis.com/translate_a/single';
  static const int _maxChunkChars = 1200;

  final Map<String, String> _cache = {};

  static String get targetLanguage =>
      KvHelper.get<String>(kTranslateToLangKey, defaultVal: '');

  static void setTargetLanguage(String code) =>
      KvHelper.set(kTranslateToLangKey, code);

  static bool get autoTranslateDescriptions =>
      KvHelper.get<bool>(kAutoTranslateDescriptionsKey, defaultVal: false);

  static void setAutoTranslateDescriptions(bool value) =>
      KvHelper.set(kAutoTranslateDescriptionsKey, value);

  static bool get autoTranslateMedia =>
      autoTranslateDescriptions &&
      KvHelper.get<bool>(kAutoTranslateMediaKey, defaultVal: true);

  static void setAutoTranslateMedia(bool value) =>
      KvHelper.set(kAutoTranslateMediaKey, value);

  static bool get autoTranslateCharacterBio =>
      autoTranslateDescriptions &&
      KvHelper.get<bool>(kAutoTranslateCharacterBioKey, defaultVal: true);

  static void setAutoTranslateCharacterBio(bool value) =>
      KvHelper.set(kAutoTranslateCharacterBioKey, value);

  static bool get autoTranslateProfileBio =>
      autoTranslateDescriptions &&
      KvHelper.get<bool>(kAutoTranslateProfileBioKey, defaultVal: true);

  static void setAutoTranslateProfileBio(bool value) =>
      KvHelper.set(kAutoTranslateProfileBioKey, value);

  static bool get autoTranslateComments =>
      autoTranslateDescriptions &&
      KvHelper.get<bool>(kAutoTranslateCommentsKey, defaultVal: false);

  static void setAutoTranslateComments(bool value) =>
      KvHelper.set(kAutoTranslateCommentsKey, value);

  static String languageName(String code) =>
      kGoogleTranslateLanguages[code] ?? code;

  String _cacheKey(String to, String text) => '$to\u0000$text';

  /// Translates [text] to [to] (defaults to [targetLanguage]).
  /// Automatically splits text longer than [_maxChunkChars] on paragraph/sentence boundaries.
  Future<String> translate(String text, {String? to}) async {
    final target = (to ?? targetLanguage).trim();
    final trimmed = text.trim();
    if (target.isEmpty || trimmed.isEmpty) return text;

    final key = _cacheKey(target, trimmed);
    final cached = _cache[key];
    if (cached != null) return cached;

    final chunks = _splitIntoChunks(trimmed, _maxChunkChars);
    final translatedChunks = await Future.wait(
      chunks.map((chunk) => _translateChunk(chunk, target)),
    );
    final result = translatedChunks.join('\n');
    _cache[key] = result;
    return result;
  }

  List<String> _splitIntoChunks(String text, int maxChars) {
    if (text.length <= maxChars) return [text];

    final chunks = <String>[];
    final paragraphs = text.split('\n');
    var current = StringBuffer();

    void flushCurrent() {
      if (current.isNotEmpty) {
        chunks.add(current.toString());
        current = StringBuffer();
      }
    }

    for (final para in paragraphs) {
      if (para.length <= maxChars) {
        if (current.isNotEmpty && current.length + 1 + para.length > maxChars) {
          flushCurrent();
        }
        if (current.isNotEmpty) current.write('\n');
        current.write(para);
        continue;
      }

      // Paragraph itself exceeds maxChars: split on sentence boundaries, then spaces.
      flushCurrent();
      final sentences = para.split(RegExp(r'(?<=[.!?])\s+'));
      for (final sentence in sentences) {
        if (sentence.length <= maxChars) {
          if (current.isNotEmpty &&
              current.length + 1 + sentence.length > maxChars) {
            flushCurrent();
          }
          if (current.isNotEmpty) current.write(' ');
          current.write(sentence);
        } else {
          flushCurrent();
          var start = 0;
          while (start < sentence.length) {
            var end = start + maxChars;
            if (end >= sentence.length) {
              chunks.add(sentence.substring(start));
              break;
            }
            final spaceIdx = sentence.lastIndexOf(' ', end);
            if (spaceIdx > start) end = spaceIdx;
            chunks.add(sentence.substring(start, end).trim());
            start = end;
            while (start < sentence.length && sentence[start] == ' ') {
              start++;
            }
          }
        }
      }
      flushCurrent();
    }
    flushCurrent();
    return chunks.isEmpty ? [text] : chunks;
  }

  Future<String> _translateChunk(String text, String to) async {
    final uri = Uri.parse(_endpoint).replace(queryParameters: {
      'client': 'gtx',
      'sl': 'auto',
      'tl': to,
      'dt': 't',
      'q': text,
    });
    final res = await http.get(uri);
    if (res.statusCode != 200) {
      throw Exception('Translation failed (${res.statusCode})');
    }
    final decoded = jsonDecode(res.body);
    if (decoded is! List || decoded.isEmpty || decoded[0] is! List) {
      return text;
    }
    final buf = StringBuffer();
    for (final part in decoded[0] as List) {
      if (part is List && part.isNotEmpty && part[0] is String) {
        buf.write(part[0] as String);
      }
    }
    return buf.isEmpty ? text : buf.toString();
  }
}
