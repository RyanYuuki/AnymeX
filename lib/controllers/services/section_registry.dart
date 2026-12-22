import 'dart:convert';

import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

class SectionScope {
  final ServicesType service;
  final String page;
  final String label;

  const SectionScope({
    required this.service,
    required this.page,
    this.label = '',
  });

  String get key => '${service.name}_$page';
  String get storageKey => 'section_order_$key';
  String get displayLabel {
    if (label.isNotEmpty) return label;
    if (page.isEmpty) return '';
    return '${page[0].toUpperCase()}${page.substring(1)}';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SectionScope &&
          other.service == service &&
          other.page == page;

  @override
  int get hashCode => Object.hash(service, page);
}

class RegisteredSection {
  final String id;
  final String title;
  final Widget? Function() builder;
  final bool defaultEnabled;

  const RegisteredSection({
    required this.id,
    required this.title,
    required this.builder,
    this.defaultEnabled = true,
  });
}

class SectionRegistry extends GetxController {
  static SectionRegistry get to => Get.find<SectionRegistry>();

  final Map<String, SectionScope> _scopes = {};
  final Map<String, List<RegisteredSection>> _sections = {};
  final Map<String, RxList<CarouselItem>> _entries = {};
  final Map<String, List<CarouselItem> Function()> _legacyLoaders = {};
  final Set<String> _loadedKeys = {};

  void registerLegacyLoader(
    SectionScope scope,
    List<CarouselItem> Function() loader,
  ) {
    _scopes[scope.key] = scope;
    _legacyLoaders[scope.key] = loader;
  }

  void register({
    required SectionScope scope,
    required String id,
    required String title,
    required Widget? Function() builder,
    bool defaultEnabled = true,
  }) {
    _scopes[scope.key] = scope;
    final list = _sections.putIfAbsent(scope.key, () => []);
    final existingIdx = list.indexWhere((e) => e.id == id);
    final section = RegisteredSection(
      id: id,
      title: title,
      builder: builder,
      defaultEnabled: defaultEnabled,
    );
    if (existingIdx >= 0) {
      list[existingIdx] = section;
    } else {
      list.add(section);
    }
    if (_loadedKeys.contains(scope.key)) {
      _reconcileScope(scope);
    }
  }

  List<SectionScope> scopesForService(ServicesType service) {
    return _scopes.values
        .where((s) =>
            s.service == service && (_sections[s.key]?.isNotEmpty ?? false))
        .toList();
  }

  String titleFor(SectionScope scope, String id) {
    final list = _sections[scope.key];
    if (list == null) return id;
    for (final s in list) {
      if (s.id == id) return s.title;
    }
    return id;
  }

  RxList<CarouselItem> entriesFor(SectionScope scope) {
    final rx = _entries.putIfAbsent(scope.key, () => <CarouselItem>[].obs);
    if (!_loadedKeys.contains(scope.key)) {
      _loadScope(scope);
    }
    return rx;
  }

  bool isEnabled(SectionScope scope, String id) {
    for (final item in entriesFor(scope)) {
      if (item.id == id) return item.enabled;
    }
    final list = _sections[scope.key];
    if (list != null) {
      for (final s in list) {
        if (s.id == id) return s.defaultEnabled;
      }
    }
    return true;
  }

  List<Widget> buildScope(SectionScope scope) {
    final items = entriesFor(scope);
    final registered = _sections[scope.key] ?? const [];
    final map = <String, RegisteredSection>{
      for (final s in registered) s.id: s,
    };
    final widgets = <Widget>[];
    for (final item in items) {
      if (!item.enabled) continue;
      final section = map[item.id];
      if (section == null) continue;
      final built = section.builder();
      if (built != null) {
        widgets.add(built);
      }
    }
    return widgets;
  }

  void toggle(SectionScope scope, String id) {
    final target = entriesFor(scope);
    final idx = target.indexWhere((e) => e.id == id);
    if (idx == -1) return;
    final item = target[idx];
    target[idx] = (id: item.id, enabled: !item.enabled);
    _saveScope(scope);
  }

  void reorder(SectionScope scope, int oldIndex, int newIndex) {
    final target = entriesFor(scope);
    if (oldIndex < 0 || oldIndex >= target.length) return;
    if (oldIndex < newIndex) newIndex -= 1;
    if (newIndex < 0 || newIndex >= target.length) return;
    final moved = target.removeAt(oldIndex);
    target.insert(newIndex, moved);
    _saveScope(scope);
  }

  void setAll(SectionScope scope, bool enabled) {
    final target = entriesFor(scope);
    target.assignAll([
      for (final item in target) (id: item.id, enabled: enabled),
    ]);
    _saveScope(scope);
  }

  void reset(SectionScope scope) {
    final registered = _sections[scope.key] ?? const [];
    final target = _entries.putIfAbsent(scope.key, () => <CarouselItem>[].obs);
    target.assignAll([
      for (final s in registered) (id: s.id, enabled: s.defaultEnabled),
    ]);
    _saveScope(scope);
  }

  void _loadScope(SectionScope scope) {
    _loadedKeys.add(scope.key);
    final registered = _sections[scope.key] ?? const [];
    final validIds = {for (final s in registered) s.id};
    final result = <CarouselItem>[];
    final seen = <String>{};

    final raw = KvHelper.get<String>(scope.storageKey, defaultVal: '');
    if (raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final entry in decoded) {
            if (entry is Map) {
              final id = entry['id']?.toString();
              final enabled = entry['enabled'];
              if (id != null &&
                  validIds.contains(id) &&
                  seen.add(id) &&
                  enabled is bool) {
                result.add((id: id, enabled: enabled));
              }
            }
          }
        }
      } catch (_) {}
    } else {
      final legacyLoader = _legacyLoaders[scope.key];
      if (legacyLoader != null) {
        try {
          for (final item in legacyLoader()) {
            if (validIds.contains(item.id) && seen.add(item.id)) {
              result.add(item);
            }
          }
        } catch (_) {}
      }
    }

    for (final s in registered) {
      if (seen.add(s.id)) {
        result.add((id: s.id, enabled: s.defaultEnabled));
      }
    }

    final target = _entries.putIfAbsent(scope.key, () => <CarouselItem>[].obs);
    target.assignAll(result);
  }

  void _reconcileScope(SectionScope scope) {
    final target = _entries[scope.key];
    if (target == null) return;
    final registered = _sections[scope.key] ?? const [];
    final validIds = {for (final s in registered) s.id};
    final result = <CarouselItem>[];
    final seen = <String>{};

    for (final item in target) {
      if (validIds.contains(item.id) && seen.add(item.id)) {
        result.add(item);
      }
    }
    for (final s in registered) {
      if (seen.add(s.id)) {
        result.add((id: s.id, enabled: s.defaultEnabled));
      }
    }
    target.assignAll(result);
  }

  void _saveScope(SectionScope scope) {
    final target = _entries[scope.key];
    if (target == null) return;
    final encoded = [
      for (final item in target) {'id': item.id, 'enabled': item.enabled},
    ];
    KvHelper.set(scope.storageKey, jsonEncode(encoded));
  }
}
