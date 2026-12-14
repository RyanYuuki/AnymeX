import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:flutter/material.dart';

class SettingsUiBlur extends StatefulWidget {
  const SettingsUiBlur({super.key});

  @override
  State<SettingsUiBlur> createState() => _SettingsUiBlurState();
}

class _SettingsUiBlurState extends State<SettingsUiBlur> {
  late bool _dialogBlurEnabled;
  late double _dialogBlurAmount;
  late bool _sheetBlurEnabled;
  late double _sheetBlurAmount;
  late bool _immediateBlur;

  @override
  void initState() {
    super.initState();
    _dialogBlurEnabled = UISettingsKeys.dialogBlurEnabled.get<bool>(true);
    _dialogBlurAmount = UISettingsKeys.dialogBlurAmount.get<double>(20.0);
    _sheetBlurEnabled = UISettingsKeys.sheetBlurEnabled.get<bool>(false);
    _sheetBlurAmount = UISettingsKeys.sheetBlurAmount.get<double>(20.0);
    _immediateBlur = UISettingsKeys.immediateBlur.get<bool>(false);
  }

  void _showDemoDialog() {
    AnymeXDialog(
      title: 'Demo Dialog',
      message: _dialogBlurEnabled
          ? 'Dialog blur is enabled (${_dialogBlurAmount.toStringAsFixed(0)} px).'
          : 'Dialog blur is currently disabled.',
      confirmText: 'Done',
      showCancelButton: false,
      onConfirm: () {},
    ).show(context);
  }

  void _showDemoSheet() {
    AnymeXSheet(
      showDragHandle: true,
      heroTitle: 'Demo Sheet',
      heroSubtitle: _sheetBlurEnabled
          ? 'Sheet blur is enabled (${_sheetBlurAmount.toStringAsFixed(0)} px).'
          : 'Sheet blur is currently disabled.',
      message:
          'Adjust the blur toggle or intensity slider to preview how bottom sheets look across the app.',
      primaryButtonText: 'Close',
      onPrimaryPressed: () => Navigator.of(context).pop(),
    ).show(context);
  }

  @override
  Widget build(BuildContext context) {
    return AnymeXScaffold(
      showHeader: true,
      headerTitle: 'Blur Control',
      body: Builder(
        builder: (ctx) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16.0,
            AnymeXHeaderScope.of(ctx),
            16.0,
            30.0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnymeXSectionBuilder(
                title: 'Blur Timing',
                children: [
                  AnymeXTile.pills<bool>(
                    icon: Icons.animation_rounded,
                    title: 'Animation Blur Mode',
                    value: _immediateBlur,
                    options: const [false, true],
                    optionLabelTransformer: (val) =>
                        val ? 'Immediate' : 'After Animation',
                    optionDescriptionTransformer: (val) => val
                        ? 'Keep blur enabled regardless of open or resize animations'
                        : 'Wait for animations to finish before applying blur',
                    onChanged: (val) {
                      setState(() => _immediateBlur = val);
                      UISettingsKeys.immediateBlur.set<bool>(val);
                    },
                  ),
                ],
              ),
              AnymeXSectionBuilder(
                title: 'Dialog Blur',
                children: [
                  AnymeXTile.toggle(
                    icon: Icons.blur_on_rounded,
                    title: 'Enable Dialog Blur',
                    subtitle: 'Apply frosted blur behind translucent dialogs',
                    value: _dialogBlurEnabled,
                    onChanged: (val) {
                      setState(() => _dialogBlurEnabled = val);
                      UISettingsKeys.dialogBlurEnabled.set<bool>(val);
                    },
                  ),
                  IgnorePointer(
                    ignoring: !_dialogBlurEnabled,
                    child: Opacity(
                      opacity: _dialogBlurEnabled ? 1.0 : 0.45,
                      child: AnymeXTile.slider(
                        icon: Icons.tune_rounded,
                        title: 'Dialog Blur Intensity',
                        subtitle: _dialogBlurEnabled
                            ? '${_dialogBlurAmount.toStringAsFixed(0)} px'
                            : 'Enable dialog blur to adjust',
                        value: _dialogBlurAmount,
                        min: 0.0,
                        max: 40.0,
                        divisions: 40,
                        onChanged: (val) {
                          setState(() => _dialogBlurAmount = val);
                          UISettingsKeys.dialogBlurAmount.set<double>(val);
                        },
                      ),
                    ),
                  ),
                ],
              ),
              AnymeXSectionBuilder(
                title: 'Sheet Blur',
                children: [
                  AnymeXTile.toggle(
                    icon: Icons.blur_circular_rounded,
                    title: 'Enable Sheet Blur',
                    subtitle: 'Apply frosted blur behind bottom sheets',
                    value: _sheetBlurEnabled,
                    onChanged: (val) {
                      setState(() => _sheetBlurEnabled = val);
                      UISettingsKeys.sheetBlurEnabled.set<bool>(val);
                    },
                  ),
                  IgnorePointer(
                    ignoring: !_sheetBlurEnabled,
                    child: Opacity(
                      opacity: _sheetBlurEnabled ? 1.0 : 0.45,
                      child: AnymeXTile.slider(
                        icon: Icons.tune_rounded,
                        title: 'Sheet Blur Intensity',
                        subtitle: _sheetBlurEnabled
                            ? '${_sheetBlurAmount.toStringAsFixed(0)} px'
                            : 'Enable sheet blur to adjust',
                        value: _sheetBlurAmount,
                        min: 0.0,
                        max: 40.0,
                        divisions: 40,
                        onChanged: (val) {
                          setState(() => _sheetBlurAmount = val);
                          UISettingsKeys.sheetBlurAmount.set<double>(val);
                        },
                      ),
                    ),
                  ),
                ],
              ),
              AnymeXSectionBuilder(
                title: 'Preview',
                children: [
                  AnymeXTile(
                    icon: Icons.open_in_new_rounded,
                    title: 'Test Demo Dialog',
                    subtitle: 'Preview current dialog blur settings',
                    onTap: _showDemoDialog,
                  ),
                  AnymeXTile(
                    icon: Icons.vertical_align_bottom_rounded,
                    title: 'Test Demo Sheet',
                    subtitle: 'Preview current bottom sheet blur settings',
                    onTap: _showDemoSheet,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
