import 'dart:io';

import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/models/app_icon_model.dart';
import 'package:anymex/utils/logger.dart';
import 'package:flutter/services.dart';

class AppIconService {
  static const MethodChannel _channel =
      MethodChannel('com.ryan.anymex/app_icon');

  static bool get isMobilePlatform => Platform.isAndroid || Platform.isIOS;

  static Future<bool> isLauncherSwitchSupported() async {
    if (!isMobilePlatform) return false;
    try {
      final supported = await _channel.invokeMethod<bool>('getSupported');
      return supported ?? false;
    } catch (e) {
      Logger.w('App icon support check failed: $e');
      return false;
    }
  }

  static Future<AppIconOption> getCurrentIcon() async {
    final stored = ThemeKeys.selectedAppIcon.get<String>('default');
    if (!isMobilePlatform) {
      return AppIconOption.byId(stored);
    }
    try {
      final nativeId = await _channel.invokeMethod<String>('getCurrentIcon');
      if (nativeId != null && nativeId.isNotEmpty) {
        ThemeKeys.selectedAppIcon.set(nativeId);
        return AppIconOption.byId(nativeId);
      }
    } catch (e) {
      Logger.w('Failed to read current launcher icon: $e');
    }
    return AppIconOption.byId(stored);
  }

  static Future<bool> setIcon(AppIconOption icon) async {
    ThemeKeys.selectedAppIcon.set(icon.id);
    if (!isMobilePlatform) {
      return false;
    }
    try {
      final ok = await _channel.invokeMethod<bool>(
        'setIcon',
        {'iconId': icon.id},
      );
      return ok ?? false;
    } catch (e) {
      Logger.e('Failed to switch launcher icon to ${icon.id}: $e');
      rethrow;
    }
  }
}
