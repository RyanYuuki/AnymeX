import 'package:anymex/l10n/l10n_extension.dart';
import 'package:get/get.dart';
import 'package:anymex/database/comments/model/discord_badge.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:flutter/material.dart';

bool _hasModRole(String? role) =>
    role != null && role.trim().isNotEmpty && role != 'user';

bool hasModRole(String? role) => _hasModRole(role);

bool isModeratorRole(String? role) => _hasModRole(role);

bool isAdminRole(String? role) =>
    ['admin', 'super_admin', 'owner', 'app_owner'].contains(role?.toLowerCase());

bool isSuperAdminRole(String? role) =>
    ['super_admin', 'owner', 'app_owner'].contains(role?.toLowerCase());

bool isOwnerRole(String? role) =>
    ['owner', 'app_owner'].contains(role?.toLowerCase());

extension CommentumRoleCheck on String? {
  bool get hasModRole => _hasModRole(this);
}

class CommentumRoleConfig {
  static Color getRoleColor(BuildContext context, String? role) {
    final colors = context.colors;
    switch (role?.toLowerCase()) {
      case 'owner':
      case 'app_owner':
      case 'appowner':
        return const Color(0xFFFFB300); // Gold
      case 'super_admin':
      case 'superadmin':
        return colors.error;
      case 'admin':
        return const Color(0xFFFB8C00); // Orange
      case 'moderator':
        return const Color(0xFF26A69A); // Teal
      default:
        return colors.onSurfaceVariant;
    }
  }

  static String getRoleLabel(String? role) {
    switch (role?.toLowerCase()) {
      case 'app_owner':
      case 'appowner':
        return Get.context!.l10n.roleCreator;
      case 'owner':
        return Get.context!.l10n.roleOwner;
      case 'super_admin':
      case 'superadmin':
        return 'Super Admin';
      case 'admin':
        return 'Admin';
      case 'moderator':
        return Get.context!.l10n.roleMod;
      default:
        return role ?? 'User';
    }
  }

  static DiscordBadge? getRoleBadge(String? role) {
    return DiscordBadge.getRoleBadge(role);
  }
}
