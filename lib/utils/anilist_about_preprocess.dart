import 'package:anymex/utils/markdown.dart';

final _renderedHtmlTagPattern = RegExp(
  r'</?(?:p|br|hr|ul|ol|li|h[1-6]|blockquote|pre|code|strong|em|del)\b[^>]*>',
  caseSensitive: false,
);

bool _looksLikeRenderedHtml(String text) =>
    _renderedHtmlTagPattern.hasMatch(text);

String preprocessAnilistAbout(String raw) {
  final source = raw.trim();
  var html = source
      .replaceAll('\u200e', '')
      .replaceAll('\u200f', '')
      .replaceAll('\u200b', '')
      .replaceAll('\u200c', '')
      .replaceAll('\u200d', '')
      .replaceAll('\u034f', '')
      .replaceAll('&lrm;', '')
      .replaceAll('&rlm;', '');

  if (!_looksLikeRenderedHtml(html)) {
    html = parseMarkdown(html);
  }

  html = html.replaceAllMapped(
    RegExp(
      r"""<span\s+class=['"]markdown_spoiler['"][^>]*>(?:\s*<span>)?([\s\S]*?)(?:</span>\s*)?</span>""",
      caseSensitive: false,
    ),
    (m) => '<details><summary>Spoiler</summary>${m[1] ?? ''}</details>',
  );

  html = html.replaceAllMapped(
    RegExp(
      r"""<div\s+class=['"]youtube['"]\s+id=['"]([^'"]+)['"][^>]*></div>""",
      caseSensitive: false,
    ),
    (m) {
      final token = m[1] ?? '';
      final id = RegExp(r'(?:v=|youtu\.be/|embed/|shorts/)([0-9A-Za-z_-]{11})')
          .firstMatch(token)
          ?.group(1);
      return '<youtube id="${id ?? token}"></youtube>';
    },
  );

  html = html.replaceAllMapped(
    RegExp(r'youtube\s?\(\s*([^\)]+)\s*\)', caseSensitive: false),
    (m) {
      final token = m[1] ?? '';
      final id = RegExp(r'(?:v=|youtu\.be/|embed/|shorts/)([0-9A-Za-z_-]{11})')
          .firstMatch(token)
          ?.group(1);
      return '<youtube id="${id ?? token.trim()}"></youtube>';
    },
  );

  html = html.replaceAllMapped(
    RegExp(r'<div\s+rel=["\x27]spoiler["\x27][^>]*>([\s\S]*?)</div>',
        caseSensitive: false),
    (m) => '<details><summary>Spoiler</summary>${m[1] ?? ''}</details>',
  );

  html = html.replaceAllMapped(
    RegExp(r'~~~([\s\S]*?)~~~'),
    (m) => '<center>${m[1] ?? ''}</center>',
  );

  html = html.replaceAllMapped(
    RegExp(r'webm\((https?://[^\)]+)\)', caseSensitive: false),
    (m) =>
        '<video><source src="${m[1] ?? ''}" type="video/webm"></source></video>',
  );

  html = html.replaceAllMapped(
    RegExp(r'img((?:\d+%?)?)?\((https?://[^\)]+)\)', caseSensitive: false),
    (m) {
      final width = (m[1] ?? '').trim();
      final src = (m[2] ?? '').trim();
      if (width.isEmpty) return '<img src="$src">';
      return '<img src="$src" width="$width">';
    },
  );

  html = html.replaceAllMapped(
    RegExp(r'\[!\[([^\]]*?)\]\((https?://[^\)]+)\)\]\((https?://[^\)]+)\)'),
    (m) =>
        '<a href="${m[3] ?? ''}"><img src="${m[2] ?? ''}" alt="${m[1] ?? ''}"></a>',
  );

  html = html.replaceAllMapped(
    RegExp(r'!\[([^\]]*?)\]\((https?://[^\)]+)\)'),
    (m) => '<img src="${m[2] ?? ''}" alt="${m[1] ?? ''}">',
  );

  html = html.replaceAllMapped(
    RegExp(r'\[([^\]]+?)\]\((https?://[^\)]+)\)'),
    (m) => '<a href="${m[2] ?? ''}">${m[1] ?? ''}</a>',
  );

  html = html.replaceAllMapped(
    RegExp(
      r'''(?<!["\\'>])(https?://(?:www\.)?anilist\.co/(?:anime|manga)/\d+(?:/[^\s<]*)?)''',
      caseSensitive: false,
    ),
    (m) => '<a href="${m[1]}">${m[1]}</a>',
  );

  html = html.replaceAllMapped(
    RegExp(
      r'''\(\s*(<a\b[^>]*href=["']https?://(?:www\.)?anilist\.co/(?:anime|manga)/\d+[^>]*>[\s\S]*?</a>)\s*\)''',
      caseSensitive: false,
    ),
    (m) => m[1] ?? '',
  );

  html = html.replaceAllMapped(
    RegExp(r'~!([\s\S]*?)!~'),
    (m) => '<details><summary>Spoiler</summary>${m[1] ?? ''}</details>',
  );

  html = html.replaceAllMapped(
    RegExp(r'___([^\n]*?)___'),
    (m) => '<em><strong>${m[1] ?? ''}</strong></em>',
  );
  html = html.replaceAllMapped(
    RegExp(r'__(?!_)([^\n]*?)(?<!_)__'),
    (m) => '<strong>${m[1] ?? ''}</strong>',
  );
  html = html.replaceAllMapped(
    RegExp(r'\*\*([^\n]*?)\*\*'),
    (m) => '<strong>${m[1] ?? ''}</strong>',
  );

  html = html
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'");

  html = html.replaceAllMapped(
    RegExp(r'(<img[^>]*>\s*(?:</a>)?)[ \t]*\n[ \t]*(?=(?:<a[^>]*>\s*)?<img)'),
    (m) =>
        '${m[1]}<div style="display:block;height:0;margin:0;padding:0;line-height:0"></div>',
  );

  html = html.replaceAll('\n', '<br>');

  html = html.replaceAll(RegExp(r'(<br\s*/?>\s*){3,}'), '<br><br>');

  return html;
}
