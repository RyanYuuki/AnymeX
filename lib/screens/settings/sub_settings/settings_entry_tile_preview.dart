import 'package:anymex/widgets/anymex_widgets/anymex_selectable_grid.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/common/media_entry_tiles/media_entry_tile_data.dart';
import 'package:anymex/widgets/common/media_entry_tiles/media_entry_tile_themes.dart';
import 'package:flutter/material.dart';

class SettingsEntryTilePreview extends StatefulWidget {
  const SettingsEntryTilePreview({super.key});

  @override
  State<SettingsEntryTilePreview> createState() =>
      _SettingsEntryTilePreviewState();
}

class _SettingsEntryTilePreviewState extends State<SettingsEntryTilePreview> {
  MediaEntryTileTheme _selectedTheme = MediaEntryTileTheme.expressive;
  MediaEntryTileMode _selectedMode = MediaEntryTileMode.detailed;
  bool _isAnime = true;

  List<MediaEntryTileData> get _samples => _isAnime
      ? [
          MediaEntryTileData(
            numberLabel: '8',
            title: 'The Power of Okarun',
            description:
                'Okarun unleashes Turbo Granny’s full speed to save Momo from the Flatwoods Monster.',
            thumbnail:
                'https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/bx171018-2ldjt5gj4f1x.jpg',
            metaLabel: '24m',
            dateLabel: '2d ago',
            ratingText: '8.7',
            progress: 0.65,
            isCurrent: true,
            isAnime: true,
          ),
          MediaEntryTileData(
            numberLabel: '7',
            title: 'To a Kinder World',
            description:
                'Acrobatic Silky’s tragic past unfolds as Aira awakens with a second chance.',
            thumbnail:
                'https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/bx171018-2ldjt5gj4f1x.jpg',
            metaLabel: '24m',
            dateLabel: '9d ago',
            ratingText: '9.4',
            progress: 1.0,
            isCompleted: true,
            isAnime: true,
          ),
          MediaEntryTileData(
            numberLabel: '9',
            title: 'Hot Spring Detour',
            description:
                'A brief breather before the alien invasion escalates at school.',
            metaLabel: '24m',
            dateLabel: 'Today',
            isFiller: true,
            isAnime: true,
          ),
        ]
      : [
          MediaEntryTileData(
            numberLabel: '142',
            title: 'The Promised Day',
            metaLabel: 'MangaPlus',
            dateLabel: '3h ago',
            progress: 0.48,
            isCurrent: true,
            hasMusic: true,
            isAnime: false,
          ),
          MediaEntryTileData(
            numberLabel: '141',
            title: 'Crimson Awakening',
            metaLabel: 'TCB Scans',
            dateLabel: '1w ago',
            progress: 1.0,
            isCompleted: true,
            isAnime: false,
          ),
          MediaEntryTileData(
            numberLabel: '143',
            title: 'Locked Preview Chapter',
            metaLabel: 'Official',
            dateLabel: 'In 2d',
            isLocked: true,
            isAnime: false,
          ),
        ];

  @override
  Widget build(BuildContext context) {
    final samples = _samples;
    return AnymeXScaffold(
      showHeader: true,
      headerTitle: 'Entry Tile Themes',
      body: Builder(
        builder: (ctx) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16,
            AnymeXHeaderScope.of(ctx),
            16,
            32,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnymeXSelectableGrid<MediaEntryTileTheme>(
                selectedValue: _selectedTheme,
                onSelected: (v) => setState(() => _selectedTheme = v),
                wrap: true,
                itemHeight: 38,
                items: [
                  for (final t in MediaEntryTileTheme.values)
                    AnymeXGridItem(value: t, label: t.displayName),
                ],
              ),
              if (_selectedTheme != MediaEntryTileTheme.grid) ...[
                const SizedBox(height: 10),
                AnymeXSelectableGrid<MediaEntryTileMode>(
                  selectedValue: _selectedMode,
                  onSelected: (v) => setState(() => _selectedMode = v),
                  itemHeight: 38,
                  items: [
                    for (final m in MediaEntryTileMode.values)
                      AnymeXGridItem(value: m, label: m.displayName),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              AnymeXTile.toggle(
                title: _isAnime ? 'Mode: Episode' : 'Mode: Chapter',
                subtitle: 'Same unified tile widget for both types',
                value: _isAnime,
                onChanged: (v) => setState(() => _isAnime = v),
              ),
              const SizedBox(height: 16),
              if (_selectedTheme == MediaEntryTileTheme.grid)
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (var i = 0; i < samples.length; i++)
                      buildMediaEntryTile(
                        context,
                        theme: _selectedTheme,
                        mode: _selectedMode,
                        data: samples[i],
                      ),
                  ],
                )
              else
                for (var i = 0; i < samples.length; i++) ...[
                  buildMediaEntryTile(
                    context,
                    theme: _selectedTheme,
                    mode: _selectedMode,
                    data: samples[i],
                    isFirst: i == 0,
                    isLast: i == samples.length - 1,
                  ),
                  if (i < samples.length - 1) const SizedBox(height: 4),
                ],
            ],
          ),
        ),
      ),
    );
  }
}
