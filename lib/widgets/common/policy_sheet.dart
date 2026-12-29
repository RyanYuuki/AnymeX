import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:expressive_loading_indicator/expressive_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:http/http.dart' as http;
import 'package:anymex/widgets/common/tile_icon_shapes.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:url_launcher/url_launcher.dart';

enum PolicyType { tos, commentPolicy, commentRules, watchTogetherPolicy }

class _PolicyCacheEntry {
  final String content;
  final DateTime fetchedAt;

  const _PolicyCacheEntry({required this.content, required this.fetchedAt});
}

final Map<PolicyType, _PolicyCacheEntry> _policyCache = {};
const Duration _policyCacheTtl = Duration(days: 1);

Future<void> showPolicySheet(BuildContext context, PolicyType type) {
  final title = switch (type) {
    PolicyType.tos => 'Terms of Service',
    PolicyType.commentPolicy => 'Comment Policy',
    PolicyType.watchTogetherPolicy => 'Watch Together Policy',
    PolicyType.commentRules => 'Comment Rules',
  };

  return AnymeXSheet.custom(
    _PolicySheetBody(type: type, title: title),
    context,
  );
}

class _PolicySheetBody extends StatefulWidget {
  final PolicyType type;
  final String title;

  const _PolicySheetBody({required this.type, required this.title});

  @override
  State<_PolicySheetBody> createState() => _PolicySheetBodyState();
}

class _PolicySheetBodyState extends State<_PolicySheetBody> {
  String? _content;
  String? _error;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadPolicy();
  }

  Future<void> _loadPolicy({bool forceRefresh = false}) async {
    final cached = _policyCache[widget.type];
    if (!forceRefresh &&
        cached != null &&
        DateTime.now().difference(cached.fetchedAt) < _policyCacheTtl) {
      if (mounted) {
        setState(() {
          _content = cached.content;
          _error = null;
          _isLoading = false;
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      const url =
          'https://raw.githubusercontent.com/RyanYuuki/AnymeX/master/TOS.md';
      final response = await http.get(Uri.parse(url));

      if (response.statusCode == 200) {
        final content = _extractSection(response.body, widget.type);
        _policyCache[widget.type] = _PolicyCacheEntry(
          content: content,
          fetchedAt: DateTime.now(),
        );
        if (mounted) {
          setState(() {
            _content = content;
            _isLoading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _error = context.l10n.failedToFetchPolicy;
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = context.l10n.errorFetchingPolicy(e.toString());
          _isLoading = false;
        });
      }
    }
  }

  String _extractSection(String raw, PolicyType type) {
    if (type == PolicyType.commentPolicy) {
      const startMarker = '## Comments System & Comment Policy';
      const endMarker = 'All moderation decisions are final.';
      final startIndex = raw.indexOf(startMarker);
      final endIndex = raw.indexOf(endMarker);
      if (startIndex != -1 && endIndex != -1) {
        return raw.substring(startIndex, endIndex + endMarker.length);
      }
    } else if (type == PolicyType.watchTogetherPolicy) {
      const startMarker = '## Watch Together (Watchium)';
      const endMarker = 'All moderation decisions are final.';
      final startIndex = raw.indexOf(startMarker);
      final firstEnd = raw.indexOf(endMarker);
      final endIndex = raw.indexOf(endMarker, firstEnd + endMarker.length);
      if (startIndex != -1 && endIndex != -1) {
        return raw.substring(startIndex, endIndex + endMarker.length);
      }
    } else if (type == PolicyType.commentRules) {
      const startMarker = '### Comment Rules';
      const endMarker =
          'Failure to follow these rules may result in comment deletion, temporary restrictions, or permanent bans from the commenting system.';
      final startIndex = raw.indexOf(startMarker);
      final endIndex = raw.indexOf(endMarker);
      if (startIndex != -1 && endIndex != -1) {
        final contentAfterHeading = raw.indexOf('\n', startIndex);
        return raw.substring(
          contentAfterHeading != -1 ? contentAfterHeading + 1 : startIndex,
          endIndex + endMarker.length,
        );
      }
    }
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.72,
      child: Column(
        children: [
          const SizedBox(height: 10),
          Center(
            child: AnymeXContainer(
              width: 40,
              height: 4,
              color: colors.outlineVariant.opaque(0.45, iReallyMeanIt: true),
              radius: 2,
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                M3EShapeContainer(
                  kind: getAppAccentShapeKind(),
                  width: 44,
                  height: 44,
                  color: colors.primaryContainer,
                  child: Center(
                    child: Icon(
                      Icons.assignment_rounded,
                      color: colors.onPrimaryContainer,
                      size: 21,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: AnymeXText(
                    widget.title,
                    size: 19,
                    variant: TextVariant.bold,
                    color: colors.onSurface,
                  ),
                ),
                Material(
                  color: colors.surfaceContainerHighest,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.pop(context),
                    child: SizedBox(
                      width: 38,
                      height: 38,
                      child: Icon(
                        Icons.close_rounded,
                        color: colors.onSurface,
                        size: 19,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _isLoading
                ? const Center(child: ExpressiveLoadingIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.error_outline_rounded,
                                size: 40,
                                color: colors.error,
                              ),
                              const SizedBox(height: 10),
                              AnymeXText(
                                _error!,
                                color: colors.onSurfaceVariant,
                                textAlign: TextAlign.center,
                                maxLines: null,
                              ),
                              const SizedBox(height: 14),
                              FilledButton.tonal(
                                onPressed: () =>
                                    _loadPolicy(forceRefresh: true),
                                child: AnymeXText(
                                  context.l10n.retry,
                                  variant: TextVariant.semiBold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                        child: MarkdownBody(
                          data: _content ?? '',
                          selectable: false,
                          softLineBreak: true,
                          styleSheet: MarkdownStyleSheet(
                            h1: Theme.of(context)
                                .textTheme
                                .headlineLarge
                                ?.copyWith(
                                  fontFamily: 'Poppins-Bold',
                                  fontWeight: FontWeight.bold,
                                  color: colors.onSurface,
                                ),
                            h2: Theme.of(context)
                                .textTheme
                                .headlineMedium
                                ?.copyWith(
                                  fontFamily: 'Poppins-Bold',
                                  fontWeight: FontWeight.bold,
                                  color: colors.onSurface,
                                ),
                            h3: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  fontFamily: 'Poppins-SemiBold',
                                  fontWeight: FontWeight.w600,
                                  color: colors.onSurface,
                                ),
                            p: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                  fontFamily: 'Poppins',
                                  height: 1.6,
                                  color: colors.onSurface
                                      .opaque(0.85, iReallyMeanIt: true),
                                ),
                            listBullet:
                                Theme.of(context).textTheme.bodyLarge?.copyWith(
                                      fontFamily: 'Poppins',
                                      color: colors.onSurface,
                                    ),
                            code: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  fontFamily: 'monospace',
                                  backgroundColor:
                                      colors.surfaceContainerHighest,
                                  color: colors.onSurface,
                                ),
                            blockquote:
                                Theme.of(context).textTheme.bodyLarge?.copyWith(
                                      fontFamily: 'Poppins',
                                      fontStyle: FontStyle.italic,
                                      color: colors.onSurface
                                          .opaque(0.7, iReallyMeanIt: true),
                                    ),
                          ),
                          onTapLink: (text, href, title) {
                            if (href != null) {
                              launchUrl(
                                Uri.parse(href),
                                mode: LaunchMode.externalApplication,
                              );
                            }
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}
