import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/controllers/extensions/extension_health_controller.dart';
import 'package:anymex/controllers/network/network_manager.dart';
import 'package:anymex/controllers/services/storage/anymex_cache_manager.dart';
import 'package:anymex/screens/other_features.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:expressive_loading_indicator/expressive_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:webview_all/webview_all.dart' as webview;

class SourcePreferenceScreen extends StatefulWidget {
  final Source source;
  const SourcePreferenceScreen({super.key, required this.source});

  @override
  State<SourcePreferenceScreen> createState() => _SourcePreferenceScreenState();
}

class _SourcePreferenceScreenState extends State<SourcePreferenceScreen> {
  Rx<List<SourcePreference>?> preference = Rx(null);

  @override
  void initState() {
    super.initState();
    loadPreferences();
  }

  Future<void> loadPreferences() async {
    preference.value = await widget.source.methods.getPreference();
  }

  Future<void> _savePreference(SourcePreference pref, dynamic value) async {
    await widget.source.methods.setPreference(pref, value);
    final currentPreferences = preference.value;
    if (currentPreferences != null) {
      preference.value = List<SourcePreference>.from(currentPreferences);
    }
    if (mounted) setState(() {});
  }

  String _listPreferenceSubtitle(ListPreference pref) {
    final entry = _listPreferenceSelectedEntry(pref);
    if (entry != null && entry.isNotEmpty) return entry;
    if (pref.summary != null && pref.summary!.isNotEmpty) return pref.summary!;
    return context.l10n.selectOptionLower;
  }

  String? _listPreferenceSelectedEntry(ListPreference pref) {
    final entries = pref.entries ?? [];
    if (entries.isEmpty) return null;

    final valueIndex = pref.valueIndex;
    if (valueIndex != null && valueIndex >= 0 && valueIndex < entries.length) {
      return entries[valueIndex];
    }

    final value = pref.value;
    final entryValues = pref.entryValues ?? [];
    final index = value == null ? -1 : entryValues.indexOf(value);
    if (index >= 0 && index < entries.length) return entries[index];

    return null;
  }

  int _initialListPreferenceIndex(ListPreference pref) {
    final entries = pref.entries ?? [];
    final valueIndex = pref.valueIndex;
    if (valueIndex != null && valueIndex >= 0 && valueIndex < entries.length) {
      return valueIndex;
    }

    final value = pref.value;
    final entryValues = pref.entryValues ?? [];
    final index = value == null ? -1 : entryValues.indexOf(value);
    if (index >= 0 && index < entries.length) return index;

    return 0;
  }

  String? _listPreferenceValueAt(ListPreference pref, int index) {
    final entryValues = pref.entryValues ?? [];
    if (index >= 0 && index < entryValues.length) return entryValues[index];
    return null;
  }

  String _multiSelectPreferenceSubtitle(MultiSelectListPreference pref) {
    final selectedEntries = _multiSelectPreferenceSelectedEntries(pref);
    if (selectedEntries.isNotEmpty) return selectedEntries.join(', ');
    if (pref.summary != null && pref.summary!.isNotEmpty) return pref.summary!;
    return context.l10n.selectMultiple;
  }

  List<String> _multiSelectPreferenceSelectedEntries(
    MultiSelectListPreference pref,
  ) {
    final selectedValues = (pref.values ?? []).toSet();
    final entries = pref.entries ?? [];
    final entryValues = pref.entryValues ?? [];

    return entries
        .asMap()
        .entries
        .where((entry) =>
            entry.key < entryValues.length &&
            selectedValues.contains(entryValues[entry.key]))
        .map((entry) => entry.value)
        .toList();
  }

  String _multiSelectPreferenceValueAt(
    MultiSelectListPreference pref,
    int index,
  ) {
    final entryValues = pref.entryValues ?? [];
    if (index >= 0 && index < entryValues.length) return entryValues[index];
    return (pref.entries ?? [])[index];
  }

  Future<void> _clearCookiesForSource() async {
    final baseUrl = widget.source.baseUrl ?? '';
    final uri = Uri.tryParse(baseUrl);
    final host = (uri != null && uri.host.isNotEmpty) ? uri.host : '';
    final cleanHost = host.replaceFirst('www.', '');

    if (host.isNotEmpty) {
      try {
        final networkManager = Get.find<NetworkManager>();
        await networkManager.cookieManager.deleteCookiesForDomain(host);
        if (cleanHost != host) {
          await networkManager.cookieManager.deleteCookiesForDomain(cleanHost);
        }
      } catch (_) {}

      try {
        final manager = webview.WebViewCookieManager();
        final cookies = await manager.getCookies(domain: Uri.parse('https://$host'));
        for (final c in cookies) {
          await manager.setCookie(
            webview.WebViewCookie(
              name: c.name,
              value: '',
              domain: c.domain,
              path: c.path,
            ),
          );
        }
      } catch (_) {}
    }

    try {
      if (host.isNotEmpty) {
        AnymeXRuntimeBridge.cookiesMap.remove(host);
        AnymeXRuntimeBridge.cookiesMap.remove(cleanHost);
        AnymeXRuntimeBridge.userAgentMap.remove(host);
        AnymeXRuntimeBridge.userAgentMap.remove(cleanHost);
      }
    } catch (_) {}

    try {
      await const MethodChannel('anymeXBridge')
          .invokeMethod('clearCookies', {'url': baseUrl});
    } catch (_) {}
  }

  Future<void> _clearCacheForSource() async {
    try {
      await webview.WebViewController().clearCache();
    } catch (_) {}
    try {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    } catch (_) {}
    try {
      await AnymeXCacheManager.instance.emptyCache();
    } catch (_) {}
    try {
      await const MethodChannel('anymeXBridge').invokeMethod('clearCache');
    } catch (_) {}
  }

  void _confirmClearCacheAndCookies(BuildContext context) {
    AnymeXDialog(
      title: context.l10n.clearCacheCookies,
      message:
          context.l10n.confirmDeleteCacheCookies(widget.source.name ?? ''),
      confirmText: context.l10n.clear,
      onConfirm: () async {
        await _clearCookiesForSource();
        await _clearCacheForSource();
        snackBar(Get.context!.l10n.cacheAndCookiesClearedFor(widget.source.name.toString()));
      },
    ).show(context);
  }

  void _confirmClearCookies(BuildContext context) {
    AnymeXDialog(
      title: context.l10n.clearCookies2,
      message:
          context.l10n.confirmDeleteCookiesCloudflare(widget.source.name ?? ''),
      confirmText: context.l10n.clear,
      onConfirm: () async {
        await _clearCookiesForSource();
        snackBar(Get.context!.l10n.cookiesClearedFor(widget.source.name.toString()));
      },
    ).show(context);
  }

  void _confirmClearCache(BuildContext context) {
    AnymeXDialog(
      title: context.l10n.clearCache,
      message:
          context.l10n.confirmDeleteTempCache(widget.source.name ?? ''),
      confirmText: context.l10n.clear,
      onConfirm: () async {
        await _clearCacheForSource();
        snackBar(Get.context!.l10n.cacheClearedFor(widget.source.name.toString()));
      },
    ).show(context);
  }

  Widget _buildHealthSection(BuildContext context) {
    final health = ExtensionHealthController.instance;
    return Obx(() {
      final record = health.recordFor(widget.source);
      final flagged = record != null;
      return AnymeXSectionBuilder(
        title: 'Extension health',
        margin: EdgeInsets.zero,
        children: [
          AnymeXTile.toggle(
            leading: const Icon(Icons.warning_amber_rounded),
            title: 'Mark as broken',
            subtitle: flagged
                ? (record.manual
                    ? 'Marked manually'
                    : (record.reason?.trim().isNotEmpty == true
                        ? record.reason!
                        : 'Extension failed'))
                : 'Show a warning badge in the extensions list',
            value: flagged,
            onChanged: (value) {
              if (value) {
                health.markFailed(
                  widget.source,
                  manual: true,
                  reason: 'Marked manually',
                );
              } else {
                health.clear(widget.source);
              }
            },
          ),
        ],
      );
    });
  }

  Widget _buildDataAndCacheSection(BuildContext context) {
    return AnymeXSectionBuilder(
      title: context.l10n.dataCache,
      margin: EdgeInsets.zero,
      children: [
        AnymeXTile(
          leading: const Icon(Icons.cleaning_services_rounded),
          title: context.l10n.clearCacheCookies,
          subtitle: context.l10n.deleteSavedCookiesCloudflareTokensAnd,
          onTap: () => _confirmClearCacheAndCookies(context),
        ),
        AnymeXTile(
          leading: const Icon(Icons.cookie_outlined),
          title: context.l10n.clearCookies2,
          subtitle: context.l10n.deleteSavedCookiesAndCloudflareTokens,
          onTap: () => _confirmClearCookies(context),
        ),
        AnymeXTile(
          leading: const Icon(Icons.cached_rounded),
          title: context.l10n.clearCache,
          subtitle: context.l10n.deleteTemporaryNetworkAndImageCache,
          onTap: () => _confirmClearCache(context),
        ),
      ],
    );
  }

  Widget _buildPreferenceTile(
    BuildContext context,
    SourcePreference pref,
    ColorScheme theme,
  ) {
    switch (pref.type) {
      case 'checkBox':
        final p = pref.checkBoxPreference!;
        return AnymeXTile.toggle(
          title: p.title ?? '',
          subtitle: p.summary ?? context.l10n.toggleSetting,
          value: p.value ?? false,
          onChanged: (v) {
            p.value = v;
            _savePreference(pref, v);
          },
        );
      case 'switch':
        final p = pref.switchPreferenceCompat!;
        return AnymeXTile.toggle(
          title: p.title ?? '',
          subtitle: p.summary ?? context.l10n.toggleSetting,
          value: p.value ?? false,
          onChanged: (v) {
            p.value = v;
            _savePreference(pref, v);
          },
        );
      case 'list':
        final p = pref.listPreference!;
        return AnymeXTile(
          title: p.title ?? '',
          subtitle: _listPreferenceSubtitle(p),
          onTap: () {
            int tempIndex = _initialListPreferenceIndex(p);
            showDialog(
              context: context,
              builder: (context) => StatefulBuilder(
                builder: (context, setDialogState) => AnymeXDialog(
                  title: p.title ?? context.l10n.selectOptionTitle,
                  onConfirm: () {
                    p.valueIndex = tempIndex;
                    final newValue = _listPreferenceValueAt(p, tempIndex);
                    p.value = newValue;
                    _savePreference(pref, newValue);
                  },
                  contentWidget: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * 0.45,
                    ),
                    child: AnymeXTileBuilder<int>(
                      items: List.generate(
                          p.entries?.length ?? 0, (index) => index),
                      selectedItem: tempIndex,
                      getTitle: (i) => p.entries![i],
                      getSubtitle: (i) => 'Option ${i + 1}',
                      lazy: true,
                      onItemPressed: (i) {
                        setDialogState(() {
                          tempIndex = i;
                        });
                      },
                    ),
                  ),
                ),
              ),
            );
          },
        );
      case 'multi_select':
        final p = pref.multiSelectListPreference!;
        return AnymeXTile(
          title: p.title ?? '',
          subtitle: _multiSelectPreferenceSubtitle(p),
          onTap: () {
            final tempSelectedValues = (p.values ?? []).toSet();
            showDialog(
              context: context,
              builder: (context) => StatefulBuilder(
                builder: (context, setDialogState) => AnymeXDialog(
                  title: p.title ?? context.l10n.selectOptionsTitle,
                  onConfirm: () {
                    p.values = tempSelectedValues.toList();
                    _savePreference(pref, p.values);
                  },
                  contentWidget: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * 0.45,
                    ),
                    child: AnymeXTileBuilder<int>(
                      items: List.generate(
                          p.entries?.length ?? 0, (index) => index),
                      isSelected: (i) {
                        final val = _multiSelectPreferenceValueAt(p, i);
                        return tempSelectedValues.contains(val);
                      },
                      getTitle: (i) => p.entries![i],
                      getSubtitle: (i) => 'Option ${i + 1}',
                      lazy: true,
                      onItemPressed: (i) {
                        final val = _multiSelectPreferenceValueAt(p, i);
                        setDialogState(() {
                          if (tempSelectedValues.contains(val)) {
                            tempSelectedValues.remove(val);
                          } else {
                            tempSelectedValues.add(val);
                          }
                        });
                      },
                      isRadio: false,
                    ),
                  ),
                ),
              ),
            );
          },
        );
      case 'text':
        final p = pref.editTextPreference!;
        return AnymeXTile(
          title: p.title ?? '',
          subtitle: p.value ?? p.text ?? context.l10n.editTextLower,
          onTap: () {
            String tempValue = p.value ?? p.text ?? '';
            showDialog(
              context: context,
              builder: (context) => AnymeXDialog(
                title: p.dialogTitle ?? p.title ?? context.l10n.editTextTitle,
                onConfirm: () {
                  p.value = tempValue;
                  p.text = tempValue;
                  _savePreference(pref, tempValue);
                },
                contentWidget: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (p.dialogMessage != null) ...[
                      AnymeXText(
                        p.dialogMessage!,
                        size: 14,
                        color: theme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: TextEditingController(text: tempValue),
                      onChanged: (val) => tempValue = val,
                      maxLines: 3,
                      minLines: 1,
                      style: TextStyle(color: theme.onSurface),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor:
                            theme.surfaceContainerHighest.opaque(0.3),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: theme.outline),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
          trailing: Icon(
            Icons.edit_rounded,
            size: 16,
            color: theme.onSurface.opaque(0.5),
          ),
          showChevron: false,
        );

      default:
        return AnymeXTile(
          title: pref.key ?? context.l10n.unknownPreference,
          subtitle: context.l10n.unsupportedType(pref.type.toString()),
          showChevron: false,
          onTap: () {},
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    var theme = context.colors;
    return AnymeXScaffold(
      body: Column(
        children: [
          NestedHeader(
            title: context.l10n.settings2(widget.source.name.toString()),
          ),
          Expanded(
            child: Obx(
              () {
                if (preference.value == null) {
                  return const Center(
                    child: ExpressiveLoadingIndicator(),
                  );
                }
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (preference.value!.isNotEmpty) ...[
                        AnymeXSectionBuilder(
                          title: context.l10n.sourcePreferences,
                          margin: EdgeInsets.zero,
                          children: preference.value!
                              .map((pref) => _buildPreferenceTile(
                                  context, pref, theme))
                              .toList(),
                        ),
                        const SizedBox(height: 16),
                      ],
                      _buildDataAndCacheSection(context),
                      const SizedBox(height: 16),
                      _buildHealthSection(context),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
