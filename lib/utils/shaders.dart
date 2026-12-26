import 'dart:io';

import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/utils/logger.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:anymex/utils/app_directories.dart';
import 'package:path/path.dart' as p;

class PlayerShaders {
  static final shaderProfiles = {
    "MID-END": {
      'Anime4K: Mode A (Fast)': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Restore_CNN_M.glsl',
        'Anime4K_Upscale_CNN_x2_M.glsl',
      ],
      'Anime4K: Mode B (Fast)': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Restore_CNN_Soft_M.glsl',
        'Anime4K_Upscale_CNN_x2_M.glsl',
      ],
      'Anime4K: Mode C (Fast)': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Upscale_Denoise_CNN_x2_M.glsl',
      ],
      'Anime4K: Mode A+A (Fast)': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Restore_CNN_VL.glsl',
        'Anime4K_Upscale_CNN_x2_VL.glsl',
        'Anime4K_Restore_CNN_M.glsl',
        'Anime4K_Upscale_CNN_x2_M.glsl',
      ],
      'Anime4K: Mode B+B (Fast)': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Restore_CNN_Soft_VL.glsl',
        'Anime4K_Upscale_CNN_x2_VL.glsl',
        'Anime4K_Restore_CNN_Soft_M.glsl',
        'Anime4K_Upscale_CNN_x2_M.glsl',
      ],
      'Anime4K: Mode C+A (Fast)': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Upscale_Denoise_CNN_x2_VL.glsl',
        'Anime4K_Restore_CNN_M.glsl',
        'Anime4K_Upscale_CNN_x2_M.glsl',
      ],
    },
    "HIGH-END": {
      'Anime4K: Mode A (HQ)': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Restore_CNN_VL.glsl',
        'Anime4K_Upscale_CNN_x2_VL.glsl',
        'Anime4K_AutoDownscalePre_x2.glsl',
        'Anime4K_AutoDownscalePre_x4.glsl',
        'Anime4K_Upscale_CNN_x2_M.glsl',
      ],
      'Anime4K: Mode B (HQ)': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Restore_CNN_Soft_VL.glsl',
        'Anime4K_Upscale_CNN_x2_VL.glsl',
        'Anime4K_AutoDownscalePre_x2.glsl',
        'Anime4K_AutoDownscalePre_x4.glsl',
        'Anime4K_Upscale_CNN_x2_M.glsl',
      ],
      'Anime4K: Mode C (HQ)': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Upscale_Denoise_CNN_x2_VL.glsl',
        'Anime4K_AutoDownscalePre_x2.glsl',
        'Anime4K_AutoDownscalePre_x4.glsl',
        'Anime4K_Upscale_CNN_x2_M.glsl',
      ],
      'Anime4K: Mode A+A (HQ)': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Restore_CNN_VL.glsl',
        'Anime4K_Upscale_CNN_x2_VL.glsl',
        'Anime4K_Restore_CNN_M.glsl',
        'Anime4K_AutoDownscalePre_x2.glsl',
        'Anime4K_AutoDownscalePre_x4.glsl',
        'Anime4K_Upscale_CNN_x2_M.glsl',
      ],
      'Anime4K: Mode B+B (HQ)': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Restore_CNN_Soft_VL.glsl',
        'Anime4K_Upscale_CNN_x2_VL.glsl',
        'Anime4K_AutoDownscalePre_x2.glsl',
        'Anime4K_AutoDownscalePre_x4.glsl',
        'Anime4K_Restore_CNN_Soft_M.glsl',
        'Anime4K_Upscale_CNN_x2_M.glsl',
      ],
      'Anime4K: Mode C+A (HQ)': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Upscale_Denoise_CNN_x2_VL.glsl',
        'Anime4K_AutoDownscalePre_x2.glsl',
        'Anime4K_AutoDownscalePre_x4.glsl',
        'Anime4K_Restore_CNN_M.glsl',
        'Anime4K_Upscale_CNN_x2_M.glsl',
      ],
    },
    "ULTRA": {
      'Anime4K: Mode A (Ultra)': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Restore_CNN_UL.glsl',
        'Anime4K_Upscale_CNN_x2_UL.glsl',
        'Anime4K_AutoDownscalePre_x2.glsl',
        'Anime4K_AutoDownscalePre_x4.glsl',
        'Anime4K_Upscale_CNN_x2_L.glsl',
      ],
      'Anime4K: Mode B (Ultra)': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Restore_CNN_Soft_UL.glsl',
        'Anime4K_Upscale_CNN_x2_UL.glsl',
        'Anime4K_AutoDownscalePre_x2.glsl',
        'Anime4K_AutoDownscalePre_x4.glsl',
        'Anime4K_Upscale_CNN_x2_L.glsl',
      ],
      'Anime4K: Mode C (Ultra)': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Upscale_Denoise_CNN_x2_UL.glsl',
        'Anime4K_AutoDownscalePre_x2.glsl',
        'Anime4K_AutoDownscalePre_x4.glsl',
        'Anime4K_Upscale_CNN_x2_L.glsl',
      ],
      'Anime4K: Mode A+A (Ultra)': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Restore_CNN_UL.glsl',
        'Anime4K_Upscale_CNN_x2_UL.glsl',
        'Anime4K_Restore_CNN_L.glsl',
        'Anime4K_AutoDownscalePre_x2.glsl',
        'Anime4K_AutoDownscalePre_x4.glsl',
        'Anime4K_Upscale_CNN_x2_L.glsl',
      ],
      'Anime4K: Mode B+B (Ultra)': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Restore_CNN_Soft_UL.glsl',
        'Anime4K_Upscale_CNN_x2_UL.glsl',
        'Anime4K_AutoDownscalePre_x2.glsl',
        'Anime4K_AutoDownscalePre_x4.glsl',
        'Anime4K_Restore_CNN_Soft_L.glsl',
        'Anime4K_Upscale_CNN_x2_L.glsl',
      ],
      'Anime4K: Mode C+A (Ultra)': [
        'Anime4K_Clamp_Highlights.glsl',
        'Anime4K_Upscale_Denoise_CNN_x2_UL.glsl',
        'Anime4K_AutoDownscalePre_x2.glsl',
        'Anime4K_AutoDownscalePre_x4.glsl',
        'Anime4K_Restore_CNN_L.glsl',
        'Anime4K_Upscale_CNN_x2_L.glsl',
      ],
    },
  };

  static const List<({String id, String title, String subtitle, String? file})>
      denoiseModes = [
    (
      id: 'off',
      title: 'Off',
      subtitle: 'No denoise pass',
      file: null,
    ),
    (
      id: 'mean',
      title: 'Soft',
      subtitle: 'Light grain cleanup (Bilateral Mean)',
      file: 'Anime4K_Denoise_Bilateral_Mean.glsl',
    ),
    (
      id: 'median',
      title: 'Balanced',
      subtitle: 'Removes speckles, keeps edges (Median)',
      file: 'Anime4K_Denoise_Bilateral_Median.glsl',
    ),
    (
      id: 'mode',
      title: 'Strong',
      subtitle: 'Flat cel smoothing for noisy video (Mode)',
      file: 'Anime4K_Denoise_Bilateral_Mode.glsl',
    ),
  ];

  static const List<({String id, String title, String subtitle, String? file})>
      extraUpscalers = [
    (
      id: 'off',
      title: 'Off (Use Anime4K)',
      subtitle: 'Use selected Anime4K mode',
      file: null,
    ),
    (
      id: 'artcnn_f32',
      title: 'ArtCNN F32',
      subtitle: 'Max quality neural upscaler',
      file: 'ArtCNN_C4F32.glsl',
    ),
    (
      id: 'artcnn_f32_dn',
      title: 'ArtCNN F32 DN',
      subtitle: 'Max quality + built-in AI denoise',
      file: 'ArtCNN_C4F32_DN.glsl',
    ),
    (
      id: 'artcnn_f16',
      title: 'ArtCNN F16',
      subtitle: 'Balanced fast neural upscaler',
      file: 'ArtCNN_C4F16.glsl',
    ),
    (
      id: 'artcnn_f16_dn',
      title: 'ArtCNN F16 DN',
      subtitle: 'Fast neural + built-in AI denoise',
      file: 'ArtCNN_C4F16_DN.glsl',
    ),
    (
      id: 'cunny_8x32_ds',
      title: 'CuNNy 8×32 DS',
      subtitle: 'Flagship ultra-sharp anime CNN',
      file: 'CuNNy-8x32-DS.glsl',
    ),
    (
      id: 'cunny_4x32_soft',
      title: 'CuNNy 4×32 SOFT',
      subtitle: 'Natural smooth anime CNN',
      file: 'CuNNy-4x32-SOFT.glsl',
    ),
    (
      id: 'fsrcnnx_x2',
      title: 'FSRCNNX x2',
      subtitle: 'Crisp fragment neural luma',
      file: 'FSRCNNX_x2_16-0-4-1.glsl',
    ),
    (
      id: 'ravu_r4',
      title: 'RAVU r4',
      subtitle: 'Fast sharp upscaler (.hook)',
      file: 'ravu-r4-yuv.hook',
    ),
  ];

  static const String krigBilateralFile = 'KrigBilateral.glsl';
  static const String ssimDownscalerFile = 'SSimDownscaler.glsl';

  static String suffixForProfile(String profile) {
    switch (profile) {
      case 'ULTRA':
        return '(Ultra)';
      case 'HIGH-END':
        return '(HQ)';
      default:
        return '(Fast)';
    }
  }

  static String getSelectedDenoiseMode() {
    final saved = PlayerUiKeys.shaderDenoiseMode.get<String>('off');
    if (denoiseModes.any((m) => m.id == saved)) return saved;
    return 'off';
  }

  static String getSelectedExtraUpscaler() {
    final saved = PlayerUiKeys.shaderExtraUpscaler.get<String>('off');
    if (extraUpscalers.any((u) => u.id == saved)) return saved;
    return 'off';
  }

  static bool getSelectedKrigBilateral() =>
      PlayerUiKeys.shaderKrigBilateral.get<bool>(false);

  static bool getSelectedSSimDownscaler() =>
      PlayerUiKeys.shaderSSimDownscaler.get<bool>(false);

  static String? getDenoiseShaderFile(String mode) {
    for (final m in denoiseModes) {
      if (m.id == mode) return m.file;
    }
    return null;
  }

  static String? getExtraUpscalerFile(String id) {
    for (final u in extraUpscalers) {
      if (u.id == id) return u.file;
    }
    return null;
  }

  static String getExtraUpscalerTitle(String id) {
    for (final u in extraUpscalers) {
      if (u.id == id) return u.title;
    }
    return 'Off';
  }

  static bool hasAnyExtraShaderActive({
    String? denoiseMode,
    String? extraUpscaler,
    bool? krigBilateral,
    bool? ssimDownscaler,
  }) {
    final d = denoiseMode ?? getSelectedDenoiseMode();
    final u = extraUpscaler ?? getSelectedExtraUpscaler();
    final k = krigBilateral ?? getSelectedKrigBilateral();
    final s = ssimDownscaler ?? getSelectedSSimDownscaler();
    return d != 'off' || u != 'off' || k || s;
  }

  /// Combines Anime4K (or an extra upscaler like ArtCNN/CuNNy/FSRCNNX/RAVU)
  /// with optional bilateral denoise pre-pass, KrigBilateral chroma upscaling,
  /// and SSimDownscaler perceptual downscaling.
  static List<String> buildShaderChain({
    required List<String> baseShaders,
    required String denoiseMode,
    String extraUpscaler = 'off',
    bool krigBilateral = false,
    bool ssimDownscaler = false,
  }) {
    final denoiseFile = getDenoiseShaderFile(denoiseMode);
    final extraFile = getExtraUpscalerFile(extraUpscaler);
    final chain = <String>[];

    if (extraFile != null) {
      if (denoiseFile != null) {
        chain.add(denoiseFile);
      }
      chain.add(extraFile);
    } else if (baseShaders.isEmpty) {
      if (denoiseFile != null) {
        chain.add(denoiseFile);
      }
    } else {
      chain.addAll(baseShaders);
      if (denoiseFile != null && !chain.contains(denoiseFile)) {
        final clampIndex = chain.indexOf('Anime4K_Clamp_Highlights.glsl');
        final insertAt = clampIndex >= 0 ? clampIndex + 1 : 0;
        chain.insert(insertAt, denoiseFile);
      }
    }

    if (krigBilateral && !chain.contains(krigBilateralFile)) {
      chain.add(krigBilateralFile);
    }
    if (ssimDownscaler && !chain.contains(ssimDownscalerFile)) {
      chain.add(ssimDownscalerFile);
    }
    return chain;
  }

  static List<String> getShaderProfiles() => shaderProfiles.keys.toList();

  static List<String> getShaders() {
    final selectedProfile = settingsController.selectedProfile;
    return shaderProfiles[selectedProfile]?.keys.toList() ?? [];
  }

  static List<String> getShaderByName(String configName) {
    final selectedProfile = settingsController.selectedProfile;
    final shaders = shaderProfiles[selectedProfile]?[configName] ?? <String>[];

    Logger.i(
        'Profile: $selectedProfile, Config: $configName, Shaders: $shaders');
    return shaders;
  }

  static Future<Directory> _getAppDirectory() async {
    if (Platform.isAndroid) {
      final primary = Directory('/storage/emulated/0/AnymeX');
      try {
        if (!await primary.exists()) {
          await primary.create(recursive: true);
        }
        return primary;
      } catch (_) {
        try {
          final ext = await getExternalStorageDirectory();
          if (ext != null) {
            final rootMatch =
                RegExp(r'^/storage/[^/]+/[^/]+').firstMatch(ext.path);
            if (rootMatch != null) {
              final rootDir = Directory('${rootMatch.group(0)}/AnymeX');
              if (!await rootDir.exists()) {
                await rootDir.create(recursive: true);
              }
              return rootDir;
            }
          }
        } catch (_) {}
      }
    }
    final documentsDir = await getAppDocumentsDirectory();
    final dir = Directory('${documentsDir.path}/AnymeX');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<String> getMpvPath() async {
    final dir = await _getAppDirectory();
    final subDir = Directory('${dir.path}/mpv');
    if (await subDir.exists()) {
      return '${dir.path}/mpv/';
    }
    return '${dir.path}/';
  }

  static Future<String> getShaderBasePath() async {
    final dir = await _getAppDirectory();
    final subDir = Directory('${dir.path}/mpv/Shaders');
    if (await subDir.exists()) {
      return '${dir.path}/mpv/Shaders/';
    }
    final mainShaders = Directory('${dir.path}/Shaders');
    if (!await mainShaders.exists()) {
      await mainShaders.create(recursive: true);
    }
    return '${dir.path}/Shaders/';
  }

  /// Returns the optional bundled `Shaders` folder next to the executable
  /// (used for portable desktop builds so extra upscalers work without manual copying).
  static String getBundledShaderBasePath() {
    final dir = p.join(p.dirname(Platform.resolvedExecutable), 'Shaders');
    return '$dir${Platform.pathSeparator}';
  }

  /// Resolves a shader filename from [userShaderDir] first, then falls back
  /// to [bundledShaderDir] if present on disk. Returns `null` when missing.
  static String? resolveShaderFilePath(
    String fileName, {
    required String userShaderDir,
    String? bundledShaderDir,
  }) {
    final userCandidate = p.join(userShaderDir, fileName);
    if (File(userCandidate).existsSync()) {
      return userCandidate;
    }
    if (bundledShaderDir != null && bundledShaderDir.isNotEmpty) {
      final bundledCandidate = p.join(bundledShaderDir, fileName);
      if (File(bundledCandidate).existsSync()) {
        return bundledCandidate;
      }
    }
    return null;
  }

  static Future<List<String>> getShaderPathsForProfile(
    String configName, {
    String? denoiseMode,
    String? extraUpscaler,
    bool? krigBilateral,
    bool? ssimDownscaler,
  }) async {
    final resolvedExtra = extraUpscaler ?? getSelectedExtraUpscaler();
    final baseShaders =
        (resolvedExtra != 'off' || configName.isEmpty || configName == 'Default')
            ? const <String>[]
            : getShaderByName(configName);
    final resolvedDenoise = denoiseMode ?? getSelectedDenoiseMode();
    final resolvedKrig = krigBilateral ?? getSelectedKrigBilateral();
    final resolvedSsim = ssimDownscaler ?? getSelectedSSimDownscaler();
    final shaderFiles = buildShaderChain(
      baseShaders: baseShaders,
      denoiseMode: resolvedDenoise,
      extraUpscaler: resolvedExtra,
      krigBilateral: resolvedKrig,
      ssimDownscaler: resolvedSsim,
    );
    final shaderFolderPath = await PlayerShaders.getShaderBasePath();
    final bundledFolderPath = getBundledShaderBasePath();

    return shaderFiles
        .map((file) => resolveShaderFilePath(
              file,
              userShaderDir: shaderFolderPath,
              bundledShaderDir: bundledFolderPath,
            ))
        .whereType<String>()
        .toList();
  }

  static Future<void> setShaders(
    dynamic player,
    String shader, {
    String? denoiseMode,
    String? extraUpscaler,
    bool? krigBilateral,
    bool? ssimDownscaler,
  }) async {
    final normalizedShader = shader == 'Default' ? '' : shader;
    settingsController.selectedShader = normalizedShader;
    final separator = Platform.isWindows ? ';' : ':';
    final paths = (await PlayerShaders.getShaderPathsForProfile(
      shader,
      denoiseMode: denoiseMode,
      extraUpscaler: extraUpscaler,
      krigBilateral: krigBilateral,
      ssimDownscaler: ssimDownscaler,
    ))
        .join(separator);
    Logger.i('Paths: $paths');
    (player.platform as dynamic).setProperty('glsl-shaders', paths);
  }

  static Future<bool> areShadersDownloaded() async {
    try {
      final basePath = await getShaderBasePath();
      final dir = Directory(basePath);

      if (!await dir.exists()) return false;

      final items = await dir.list().toList();
      return items.isNotEmpty;
    } catch (e) {
      debugPrint('Error checking shader directories: $e');
      return false;
    }
  }

  static Future<bool> createMpvConfigFolder() async {
    try {
      final configPath = await getMpvConfigPath();
      final configFile = File(configPath);
      final configDir = configFile.parent;

      if (!await configDir.exists()) {
        await configDir.create(recursive: true);
      }

      if (!await configFile.exists()) {
        try {
          final oldDocsDir = await getAppDocumentsDirectory();
          final oldFile = File('${oldDocsDir.path}/AnymeX/mpv/mpv.conf');
          if (await oldFile.exists()) {
            final content = await oldFile.readAsString();
            await configFile.writeAsString(content);
            return true;
          }
        } catch (_) {}
        await configFile.writeAsString('');
      }

      return true;
    } catch (e) {
      debugPrint('Error creating MPV config folder/file: $e');
      return false;
    }
  }

  static Future<String> getMpvConfigPath() async {
    final dir = await _getAppDirectory();
    final directFile = File('${dir.path}/mpv.conf');
    final subFile = File('${dir.path}/mpv/mpv.conf');
    if (await subFile.exists() && !await directFile.exists()) {
      return subFile.path;
    }
    return directFile.path;
  }

  static Future<bool> doesMpvConfigExist() async {
    try {
      final configPath = await getMpvConfigPath();
      final configFile = File(configPath);
      return await configFile.exists();
    } catch (e) {
      debugPrint('Error checking MPV config existence: $e');
      return false;
    }
  }
}
