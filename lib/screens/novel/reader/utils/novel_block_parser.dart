import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

class NovelParseRequest {
  final String html;
  final bool cleanText;
  final List<Map<String, String>> replacementRules;

  const NovelParseRequest({
    required this.html,
    this.cleanText = false,
    this.replacementRules = const [],
  });
}

sealed class NovelBlock {
  const NovelBlock();
}

class NovelTextBlock extends NovelBlock {
  final List<NovelInlineSpan> spans;
  final int headingLevel;
  final bool isBlockquote;
  final bool isCodeBlock;
  final String plainText;

  const NovelTextBlock({
    required this.spans,
    required this.plainText,
    this.headingLevel = 0,
    this.isBlockquote = false,
    this.isCodeBlock = false,
  });
}

class NovelImageBlock extends NovelBlock {
  final String src;
  final String alt;

  const NovelImageBlock({
    required this.src,
    this.alt = '',
  });
}

class NovelDividerBlock extends NovelBlock {
  const NovelDividerBlock();
}

sealed class NovelInlineSpan {
  const NovelInlineSpan();
}

class NovelTextSpan extends NovelInlineSpan {
  final String text;
  final bool bold;
  final bool italic;
  final bool underline;
  final bool strikethrough;
  final bool code;
  final String? link;
  final String? footnoteTarget;

  const NovelTextSpan({
    required this.text,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strikethrough = false,
    this.code = false,
    this.link,
    this.footnoteTarget,
  });
}

class NovelRubySpan extends NovelInlineSpan {
  final String baseText;
  final String rubyText;

  const NovelRubySpan({
    required this.baseText,
    required this.rubyText,
  });
}

class _SpanStyle {
  final bool bold;
  final bool italic;
  final bool underline;
  final bool strikethrough;
  final bool code;
  final String? link;
  final String? footnoteTarget;

  const _SpanStyle({
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strikethrough = false,
    this.code = false,
    this.link,
    this.footnoteTarget,
  });

  _SpanStyle copyWith({
    bool? bold,
    bool? italic,
    bool? underline,
    bool? strikethrough,
    bool? code,
    String? link,
    String? footnoteTarget,
  }) {
    return _SpanStyle(
      bold: bold ?? this.bold,
      italic: italic ?? this.italic,
      underline: underline ?? this.underline,
      strikethrough: strikethrough ?? this.strikethrough,
      code: code ?? this.code,
      link: link ?? this.link,
      footnoteTarget: footnoteTarget ?? this.footnoteTarget,
    );
  }
}

List<NovelBlock> parseNovelBlocksIsolate(NovelParseRequest req) {
  final doc = html_parser.parse(req.html);
  final body = doc.body ?? doc.documentElement;
  if (body == null) return const [];

  final blocks = <NovelBlock>[];
  final pendingInline = <NovelInlineSpan>[];

  void flushPending({int headingLevel = 0, bool isBlockquote = false, bool isCodeBlock = false}) {
    if (pendingInline.isEmpty) return;
    final trimmed = _trimSpans(pendingInline);
    pendingInline.clear();
    if (trimmed.isEmpty) return;
    final plain = _spansPlainText(trimmed);
    if (plain.trim().isEmpty) return;
    blocks.add(NovelTextBlock(
      spans: trimmed,
      plainText: plain,
      headingLevel: headingLevel,
      isBlockquote: isBlockquote,
      isCodeBlock: isCodeBlock,
    ));
  }

  void walkNode(dom.Node node, _SpanStyle style) {
    if (node is dom.Text) {
      var text = node.text.replaceAll('\r', '');
      text = text.replaceAll(RegExp(r'\s+'), ' ');
      text = _applyTransforms(text, req.cleanText, req.replacementRules);
      if (text.isNotEmpty) {
        pendingInline.add(NovelTextSpan(
          text: text,
          bold: style.bold,
          italic: style.italic,
          underline: style.underline,
          strikethrough: style.strikethrough,
          code: style.code,
          link: style.link,
          footnoteTarget: style.footnoteTarget,
        ));
      }
      return;
    }

    if (node is! dom.Element) return;
    final tag = node.localName?.toLowerCase() ?? '';

    if (tag == 'script' || tag == 'style' || tag == 'noscript') return;

    if (tag == 'br') {
      pendingInline.add(const NovelTextSpan(text: '\n'));
      return;
    }

    if (tag == 'hr') {
      flushPending();
      blocks.add(const NovelDividerBlock());
      return;
    }

    if (tag == 'img') {
      flushPending();
      final src = node.attributes['src'] ?? node.attributes['data-src'] ?? '';
      if (src.isNotEmpty) {
        blocks.add(NovelImageBlock(
          src: src,
          alt: node.attributes['alt'] ?? '',
        ));
      }
      return;
    }

    if (tag == 'ruby') {
      final baseBuf = StringBuffer();
      final rubyBuf = StringBuffer();
      for (final child in node.nodes) {
        if (child is dom.Element) {
          final cTag = child.localName?.toLowerCase() ?? '';
          if (cTag == 'rt') {
            rubyBuf.write(child.text.trim());
          } else if (cTag != 'rp') {
            baseBuf.write(child.text.trim());
          }
        } else if (child is dom.Text) {
          baseBuf.write(child.text.trim());
        }
      }
      final base = baseBuf.toString();
      final ruby = rubyBuf.toString();
      if (base.isNotEmpty) {
        if (ruby.isNotEmpty) {
          pendingInline.add(NovelRubySpan(baseText: base, rubyText: ruby));
        } else {
          pendingInline.add(NovelTextSpan(text: base));
        }
      }
      return;
    }

    final isBlock = const {
      'p',
      'div',
      'section',
      'article',
      'blockquote',
      'pre',
      'li',
      'h1',
      'h2',
      'h3',
      'h4',
      'h5',
      'h6',
    }.contains(tag);

    final headingLevel = switch (tag) {
      'h1' => 1,
      'h2' => 2,
      'h3' => 3,
      'h4' => 4,
      'h5' => 5,
      'h6' => 6,
      _ => 0,
    };

    if (isBlock) {
      flushPending();
      if (tag == 'li') {
        pendingInline.add(const NovelTextSpan(text: '• '));
      }
    }

    var nextStyle = style;
    if (tag == 'b' || tag == 'strong' || headingLevel > 0) {
      nextStyle = nextStyle.copyWith(bold: true);
    } else if (tag == 'i' || tag == 'em') {
      nextStyle = nextStyle.copyWith(italic: true);
    } else if (tag == 'u') {
      nextStyle = nextStyle.copyWith(underline: true);
    } else if (tag == 's' || tag == 'del' || tag == 'strike') {
      nextStyle = nextStyle.copyWith(strikethrough: true);
    } else if (tag == 'code' || tag == 'pre') {
      nextStyle = nextStyle.copyWith(code: true);
    } else if (tag == 'a') {
      final href = node.attributes['href'];
      final isFootnote = href != null && href.startsWith('#');
      nextStyle = nextStyle.copyWith(
        link: href,
        footnoteTarget: isFootnote ? href.substring(1) : null,
      );
    }

    for (final child in node.nodes) {
      walkNode(child, nextStyle);
    }

    if (isBlock) {
      flushPending(
        headingLevel: headingLevel,
        isBlockquote: tag == 'blockquote',
        isCodeBlock: tag == 'pre',
      );
    }
  }

  for (final child in body.nodes) {
    walkNode(child, const _SpanStyle());
  }
  flushPending();
  return blocks;
}

String _applyTransforms(
  String input,
  bool cleanText,
  List<Map<String, String>> rules,
) {
  var out = input;
  if (cleanText) {
    out = out
        .replaceAll('\u00A0', ' ')
        .replaceAll('“', '"')
        .replaceAll('”', '"')
        .replaceAll('‘', "'")
        .replaceAll('’', "'")
        .replaceAll('—', ' - ');
  }
  for (final rule in rules) {
    final find = rule['find'] ?? '';
    final replace = rule['replace'] ?? '';
    if (find.isEmpty) continue;
    out = out.replaceAll(find, replace);
  }
  return out;
}

List<NovelInlineSpan> _trimSpans(List<NovelInlineSpan> spans) {
  final result = List<NovelInlineSpan>.from(spans);
  while (result.isNotEmpty) {
    final first = result.first;
    if (first is NovelTextSpan) {
      final t = first.text.trimLeft();
      if (t.isEmpty) {
        result.removeAt(0);
        continue;
      }
      result[0] = NovelTextSpan(
        text: t,
        bold: first.bold,
        italic: first.italic,
        underline: first.underline,
        strikethrough: first.strikethrough,
        code: first.code,
        link: first.link,
        footnoteTarget: first.footnoteTarget,
      );
    }
    break;
  }
  while (result.isNotEmpty) {
    final last = result.last;
    if (last is NovelTextSpan) {
      final t = last.text.trimRight();
      if (t.isEmpty) {
        result.removeLast();
        continue;
      }
      result[result.length - 1] = NovelTextSpan(
        text: t,
        bold: last.bold,
        italic: last.italic,
        underline: last.underline,
        strikethrough: last.strikethrough,
        code: last.code,
        link: last.link,
        footnoteTarget: last.footnoteTarget,
      );
    }
    break;
  }
  return result;
}

String _spansPlainText(List<NovelInlineSpan> spans) {
  final sb = StringBuffer();
  for (final span in spans) {
    if (span is NovelTextSpan) {
      sb.write(span.text);
    } else if (span is NovelRubySpan) {
      sb.write(span.baseText);
    }
  }
  return sb.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}
