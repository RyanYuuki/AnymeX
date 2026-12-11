import 'dart:io';

import 'package:anymex/services/shortcuts/shortcut_binding.dart';
import 'package:flutter/services.dart';

/// Where a shortcut is active. Scoped shortcuts win over [global] ones.
enum ShortcutScope {
  global('General'),
  player('Video Player'),
  mangaReader('Manga Reader'),
  novelReader('Novel Reader'),
  mediaSearch('Media Search'),
  onlineAnimeList('Online Anime/Movie List'),
  onlineMangaShowsList('Online Manga/Shows List');

  final String label;
  const ShortcutScope(this.label);
}

/// One thing the user can trigger with the keyboard.
class ShortcutAction {
  final String id;
  final String title;
  final String category;
  final ShortcutScope scope;
  final List<ShortcutBinding> defaults;
  final List<String> searchTags;

  /// Fire again while the key is held (seek, volume, scrolling).
  final bool allowRepeat;

  /// Do nothing while the video player / a reader is open
  /// (e.g. switching tabs behind the player).
  final bool blockInImmersive;

  const ShortcutAction({
    required this.id,
    required this.title,
    required this.category,
    required this.scope,
    this.defaults = const [],
    this.searchTags = const [],
    this.allowRepeat = false,
    this.blockInImmersive = false,
  });
}

typedef _L = LogicalKeyboardKey;

ShortcutBinding _mod(LogicalKeyboardKey k,
        {bool alt = false, bool shift = false}) =>
    ShortcutBinding.mod(k, alt: alt, shift: shift);
ShortcutBinding _k(LogicalKeyboardKey k,
        {bool ctrl = false, bool alt = false, bool shift = false}) =>
    ShortcutBinding.key(k, ctrl: ctrl, alt: alt, shift: shift);

/// Every shortcut the app knows about. The [ShortcutAction.id] is what gets
/// persisted, so never rename an id once released.
abstract final class ShortcutActions {
  // ---------------------------------------------------------------- global
  static const _nav = 'Navigation';
  static const _service = 'Tracker Service';
  static const _library = 'Library';
  static const _history = 'History';
  static const _settings = 'Open Settings Pages';
  static const _appearance = 'Appearance';
  static const _window = 'Window';

  static final List<ShortcutAction> global = [
    // Navigation (tabs)
    ShortcutAction(
        id: 'nav.home', title: 'Go to Home', category: _nav,
        scope: ShortcutScope.global, blockInImmersive: true,
        defaults: [_mod(_L.digit1)], searchTags: ['tab', 'main']),
    ShortcutAction(
        id: 'nav.discover', title: 'Go to Discover', category: _nav,
        scope: ShortcutScope.global, blockInImmersive: true,
        defaults: [_mod(_L.digit2)], searchTags: ['tab', 'browse']),
    ShortcutAction(
        id: 'nav.anime', title: 'Go to Anime', category: _nav,
        scope: ShortcutScope.global, blockInImmersive: true,
        defaults: [_mod(_L.digit3)], searchTags: ['tab']),
    ShortcutAction(
        id: 'nav.manga', title: 'Go to Manga', category: _nav,
        scope: ShortcutScope.global, blockInImmersive: true,
        defaults: [_mod(_L.digit4)], searchTags: ['tab']),
    ShortcutAction(
        id: 'nav.novel', title: 'Go to Novels', category: _nav,
        scope: ShortcutScope.global, blockInImmersive: true,
        defaults: [_mod(_L.digit5)], searchTags: ['tab', 'light novel']),
    ShortcutAction(
        id: 'nav.library', title: 'Go to Library', category: _nav,
        scope: ShortcutScope.global, blockInImmersive: true,
        defaults: [_mod(_L.digit6)], searchTags: ['tab', 'list']),
    ShortcutAction(
        id: 'nav.history', title: 'Go to History', category: _nav,
        scope: ShortcutScope.global, blockInImmersive: true,
        defaults: [_mod(_L.digit7)], searchTags: ['tab', 'recent']),
    ShortcutAction(
        id: 'nav.stats', title: 'Go to Stats', category: _nav,
        scope: ShortcutScope.global, blockInImmersive: true,
        defaults: [_mod(_L.digit8)], searchTags: ['tab', 'statistics']),
    ShortcutAction(
        id: 'nav.extensions', title: 'Go to Extensions', category: _nav,
        scope: ShortcutScope.global, blockInImmersive: true,
        defaults: [_mod(_L.digit9)], searchTags: ['tab', 'sources']),
    ShortcutAction(
        id: 'nav.search', title: 'Search', category: _nav,
        scope: ShortcutScope.global, blockInImmersive: true,
        defaults: [_mod(_L.keyK), _mod(_L.keyF)],
        searchTags: ['find', 'quick search']),
    ShortcutAction(
        id: 'library.search', title: 'Search Library', category: _nav,
        scope: ShortcutScope.global, blockInImmersive: true,
        searchTags: ['find', 'filter', 'my library']),
    ShortcutAction(
        id: 'library.sortOptions', title: 'Open Library Sort & Layout Options',
        category: _library, scope: ShortcutScope.global,
        blockInImmersive: true, searchTags: ['sort', 'layout']),
    ShortcutAction(
        id: 'library.openLocal', title: 'Open Local Library',
        category: _library, scope: ShortcutScope.global,
        blockInImmersive: true, searchTags: ['folders', 'offline']),
    ShortcutAction(
        id: 'history.search', title: 'Search History', category: _history,
        scope: ShortcutScope.global, blockInImmersive: true,
        searchTags: ['find', 'filter', 'recent']),
    ShortcutAction(
        id: 'nav.back', title: 'Go Back / Exit Fullscreen', category: _nav,
        scope: ShortcutScope.global,
        defaults: [_k(_L.escape), _mod(_L.bracketLeft)],
        searchTags: ['close', 'escape', 'return', 'pop']),

    // Tracker service
    ShortcutAction(
        id: 'service.anilist', title: 'Switch to AniList',
        category: _service, scope: ShortcutScope.global,
        blockInImmersive: true, searchTags: ['tracker', 'account']),
    ShortcutAction(
        id: 'service.mal', title: 'Switch to MyAnimeList',
        category: _service, scope: ShortcutScope.global,
        blockInImmersive: true, searchTags: ['tracker', 'mal', 'account']),
    ShortcutAction(
        id: 'service.simkl', title: 'Switch to SIMKL',
        category: _service, scope: ShortcutScope.global,
        blockInImmersive: true, searchTags: ['tracker', 'account']),

    // Settings
    ShortcutAction(
        id: 'settings.open', title: 'Open Settings', category: _settings,
        scope: ShortcutScope.global, blockInImmersive: true,
        defaults: [_mod(_L.comma)], searchTags: ['preferences', 'options']),
    ShortcutAction(
        id: 'settings.shortcuts', title: 'Open Keyboard Shortcuts',
        category: _settings, scope: ShortcutScope.global,
        blockInImmersive: true, defaults: [_mod(_L.slash)],
        searchTags: ['hotkeys', 'keybindings', 'keys']),
    ShortcutAction(
        id: 'settings.theme', title: 'Open Theme Settings',
        category: _settings, scope: ShortcutScope.global,
        blockInImmersive: true, defaults: [_mod(_L.keyT, alt: true)],
        searchTags: ['colors', 'dark', 'light']),
    ShortcutAction(
        id: 'settings.ui', title: 'Open UI Settings', category: _settings,
        scope: ShortcutScope.global, blockInImmersive: true,
        defaults: [_mod(_L.keyU, alt: true)],
        searchTags: ['interface', 'layout', 'navbar']),
    ShortcutAction(
        id: 'settings.player', title: 'Open Player Settings',
        category: _settings, scope: ShortcutScope.global,
        blockInImmersive: true, defaults: [_mod(_L.keyP, alt: true)],
        searchTags: ['video', 'playback', 'subtitles']),
    ShortcutAction(
        id: 'settings.reader', title: 'Open Reader Settings',
        category: _settings, scope: ShortcutScope.global,
        blockInImmersive: true, defaults: [_mod(_L.keyR, alt: true)],
        searchTags: ['manga', 'novel', 'reading']),
    ShortcutAction(
        id: 'settings.downloads', title: 'Open Download Settings',
        category: _settings, scope: ShortcutScope.global,
        blockInImmersive: true, defaults: [_mod(_L.keyD, alt: true)]),
    ShortcutAction(
        id: 'settings.services', title: 'Open Services Settings',
        category: _settings, scope: ShortcutScope.global,
        blockInImmersive: true, defaults: [_mod(_L.keyS, alt: true)],
        searchTags: ['anilist', 'mal', 'simkl', 'accounts']),
    ShortcutAction(
        id: 'settings.discord', title: 'Open Discord RPC Settings',
        category: _settings, scope: ShortcutScope.global,
        blockInImmersive: true, searchTags: ['presence', 'rpc']),
    ShortcutAction(
        id: 'settings.comments', title: 'Open Comments Settings',
        category: _settings, scope: ShortcutScope.global,
        blockInImmersive: true, defaults: [_mod(_L.keyC, alt: true)]),
    ShortcutAction(
        id: 'settings.content', title: 'Open Content & Preferences',
        category: _settings, scope: ShortcutScope.global,
        blockInImmersive: true, searchTags: ['language', 'nsfw']),
    ShortcutAction(
        id: 'settings.extensions', title: 'Open Extension Settings',
        category: _settings, scope: ShortcutScope.global,
        blockInImmersive: true, defaults: [_mod(_L.keyE, alt: true)],
        searchTags: ['sources', 'repos', 'addons']),
    ShortcutAction(
        id: 'settings.storage', title: 'Open Storage & Backup',
        category: _settings, scope: ShortcutScope.global,
        blockInImmersive: true, searchTags: ['backup', 'cache', 'restore']),
    ShortcutAction(
        id: 'settings.cloudSync', title: 'Open Cloud Sync',
        category: _settings, scope: ShortcutScope.global,
        blockInImmersive: true, searchTags: ['webdav', 'sync']),
    ShortcutAction(
        id: 'settings.network', title: 'Open Network Settings',
        category: _settings, scope: ShortcutScope.global,
        blockInImmersive: true, defaults: [_mod(_L.keyN, alt: true)],
        searchTags: ['dns', 'proxy', 'performance']),
    ShortcutAction(
        id: 'settings.logs', title: 'Open Logs', category: _settings,
        scope: ShortcutScope.global, blockInImmersive: true,
        defaults: [_mod(_L.keyL, alt: true)], searchTags: ['debug']),
    ShortcutAction(
        id: 'settings.donation', title: 'Open Donation Page',
        category: _settings, scope: ShortcutScope.global,
        blockInImmersive: true, searchTags: ['support', 'ko-fi']),
    ShortcutAction(
        id: 'settings.about', title: 'Open About', category: _settings,
        scope: ShortcutScope.global, blockInImmersive: true,
        searchTags: ['version', 'updates']),

    // Appearance
    ShortcutAction(
        id: 'theme.toggle', title: 'Toggle Light / Dark Theme',
        category: _appearance, scope: ShortcutScope.global,
        defaults: [_mod(_L.keyL, shift: true)],
        searchTags: ['dark mode', 'light mode', 'switch']),
    ShortcutAction(
        id: 'theme.light', title: 'Switch to Light Theme',
        category: _appearance, scope: ShortcutScope.global),
    ShortcutAction(
        id: 'theme.dark', title: 'Switch to Dark Theme',
        category: _appearance, scope: ShortcutScope.global),
    ShortcutAction(
        id: 'theme.system', title: 'Follow System Theme',
        category: _appearance, scope: ShortcutScope.global),
    ShortcutAction(
        id: 'theme.oled', title: 'Toggle OLED Mode', category: _appearance,
        scope: ShortcutScope.global, searchTags: ['black', 'amoled']),

    // Window
    ShortcutAction(
        id: 'window.fullscreen', title: 'Toggle Fullscreen',
        category: _window, scope: ShortcutScope.global,
        defaults: [
          _k(_L.f11),
          _k(_L.enter, alt: true),
          if (Platform.isMacOS) _k(_L.keyF, ctrl: true).withMeta(),
        ],
        searchTags: ['full screen', 'maximize']),
    ShortcutAction(
        id: 'window.minimize', title: 'Minimize Window', category: _window,
        scope: ShortcutScope.global, defaults: [_mod(_L.keyM)],
        searchTags: ['hide']),
  ];

  // ---------------------------------------------------------------- player
  static const _pb = 'Playback';
  static const _pv = 'Volume & Display';
  static const _pe = 'Episodes';
  static const _ps = 'Shaders';

  static final List<ShortcutAction> player = [
    ShortcutAction(
        id: 'player.playPause', title: 'Play / Pause', category: _pb,
        scope: ShortcutScope.player,
        defaults: [_k(_L.space), _k(_L.keyK)], searchTags: ['toggle']),
    ShortcutAction(
        id: 'player.seekForward', title: 'Seek Forward', category: _pb,
        scope: ShortcutScope.player, allowRepeat: true,
        defaults: [_k(_L.arrowRight)], searchTags: ['skip', 'fast forward']),
    ShortcutAction(
        id: 'player.seekBackward', title: 'Seek Backward', category: _pb,
        scope: ShortcutScope.player, allowRepeat: true,
        defaults: [_k(_L.arrowLeft)], searchTags: ['rewind']),
    ShortcutAction(
        id: 'player.seekForwardLong', title: 'Seek Forward 30s',
        category: _pb, scope: ShortcutScope.player, allowRepeat: true,
        defaults: [_k(_L.arrowRight, shift: true)]),
    ShortcutAction(
        id: 'player.seekBackwardLong', title: 'Seek Backward 30s',
        category: _pb, scope: ShortcutScope.player, allowRepeat: true,
        defaults: [_k(_L.arrowLeft, shift: true)]),
    ShortcutAction(
        id: 'player.skipSegment', title: 'Skip Intro / Outro',
        category: _pb, scope: ShortcutScope.player,
        defaults: [_k(_L.keyS)], searchTags: ['opening', 'ending', 'op', 'ed']),
    ShortcutAction(
        id: 'player.speedUp', title: 'Increase Speed', category: _pb,
        scope: ShortcutScope.player, allowRepeat: true,
        defaults: [_k(_L.bracketRight)], searchTags: ['faster', 'rate']),
    ShortcutAction(
        id: 'player.speedDown', title: 'Decrease Speed', category: _pb,
        scope: ShortcutScope.player, allowRepeat: true,
        defaults: [_k(_L.bracketLeft)], searchTags: ['slower', 'rate']),
    ShortcutAction(
        id: 'player.speedReset', title: 'Reset Speed to 1x', category: _pb,
        scope: ShortcutScope.player, defaults: [_k(_L.backspace)]),
    ShortcutAction(
        id: 'player.volumeUp', title: 'Volume Up', category: _pv,
        scope: ShortcutScope.player, allowRepeat: true,
        defaults: [_k(_L.arrowUp)], searchTags: ['louder']),
    ShortcutAction(
        id: 'player.volumeDown', title: 'Volume Down', category: _pv,
        scope: ShortcutScope.player, allowRepeat: true,
        defaults: [_k(_L.arrowDown)], searchTags: ['quieter']),
    ShortcutAction(
        id: 'player.mute', title: 'Mute / Unmute', category: _pv,
        scope: ShortcutScope.player, defaults: [_k(_L.keyM)]),
    ShortcutAction(
        id: 'player.fullscreen', title: 'Toggle Fullscreen', category: _pv,
        scope: ShortcutScope.player, defaults: [_k(_L.keyF)]),
    ShortcutAction(
        id: 'player.toggleControls', title: 'Show / Hide Controls',
        category: _pv, scope: ShortcutScope.player,
        defaults: [_k(_L.keyH)], searchTags: ['ui', 'overlay']),
    ShortcutAction(
        id: 'player.toggleTimestampMode', title: 'Toggle Playback Time Display',
        category: _pv, scope: ShortcutScope.player,
        searchTags: ['remaining', 'elapsed', 'timestamp']),
    ShortcutAction(
        id: 'player.openChaptersPane', title: 'Open Chapters & Timestamps',
        category: _pe, scope: ShortcutScope.player,
        searchTags: ['pane', 'timestamps']),
    ShortcutAction(
        id: 'player.openEpisodePlaylist', title: 'Open Episode Playlist',
        category: _pe, scope: ShortcutScope.player,
        searchTags: ['episodes', 'playlist']),
    ShortcutAction(
        id: 'player.openSubtitlesPane', title: 'Open Subtitle Pane',
        category: _pv, scope: ShortcutScope.player,
        searchTags: ['captions', 'tracks']),
    ShortcutAction(
        id: 'player.openAudioPane', title: 'Open Audio Track Pane',
        category: _pv, scope: ShortcutScope.player,
        searchTags: ['sound']),
    ShortcutAction(
        id: 'player.openSourceQualityPane', title: 'Open Source & Quality Pane',
        category: _pv, scope: ShortcutScope.player,
        searchTags: ['server', 'resolution']),
    ShortcutAction(
        id: 'player.openSubtitleSyncPane', title: 'Open Subtitle Sync Pane',
        category: _pv, scope: ShortcutScope.player,
        searchTags: ['sync', 'offset']),
    ShortcutAction(
        id: 'player.videoFit', title: 'Cycle Video Fit', category: _pv,
        scope: ShortcutScope.player, defaults: [_k(_L.keyZ)],
        searchTags: ['aspect ratio', 'zoom', 'cover', 'contain']),
    ShortcutAction(
        id: 'player.nextEpisode', title: 'Next Episode', category: _pe,
        scope: ShortcutScope.player, defaults: [_k(_L.keyN)]),
    ShortcutAction(
        id: 'player.prevEpisode', title: 'Previous Episode', category: _pe,
        scope: ShortcutScope.player, defaults: [_k(_L.keyP)]),
    for (var i = 1; i <= 6; i++)
      ShortcutAction(
          id: 'player.shader$i',
          title: 'Apply Shader Preset $i',
          category: _ps,
          scope: ShortcutScope.player,
          defaults: [_k(_digit(i), ctrl: true)],
          searchTags: ['anime4k', 'upscale']),
    ShortcutAction(
        id: 'player.shaderClear', title: 'Clear Shaders', category: _ps,
        scope: ShortcutScope.player,
        defaults: [_k(_L.digit0, ctrl: true)]),
  ];

  // ---------------------------------------------------------- manga reader
  static const _rp = 'Pages';
  static const _rc = 'Chapters';
  static const _rv = 'View';

  static final List<ShortcutAction> manga = [
    ShortcutAction(
        id: 'reader.nextPage', title: 'Next Page', category: _rp,
        scope: ShortcutScope.mangaReader, allowRepeat: true,
        defaults: [_k(_L.arrowDown), _k(_L.pageDown), _k(_L.space)]),
    ShortcutAction(
        id: 'reader.prevPage', title: 'Previous Page', category: _rp,
        scope: ShortcutScope.mangaReader, allowRepeat: true,
        defaults: [_k(_L.arrowUp), _k(_L.pageUp)]),
    ShortcutAction(
        id: 'reader.pageRight', title: 'Page Right (follows reading direction)',
        category: _rp, scope: ShortcutScope.mangaReader, allowRepeat: true,
        defaults: [_k(_L.arrowRight)]),
    ShortcutAction(
        id: 'reader.pageLeft', title: 'Page Left (follows reading direction)',
        category: _rp, scope: ShortcutScope.mangaReader, allowRepeat: true,
        defaults: [_k(_L.arrowLeft)]),
    ShortcutAction(
        id: 'reader.nextChapter', title: 'Next Chapter', category: _rc,
        scope: ShortcutScope.mangaReader, defaults: [_k(_L.bracketRight)]),
    ShortcutAction(
        id: 'reader.prevChapter', title: 'Previous Chapter', category: _rc,
        scope: ShortcutScope.mangaReader, defaults: [_k(_L.bracketLeft)]),
    ShortcutAction(
        id: 'reader.toggleControls', title: 'Show / Hide Controls',
        category: _rv, scope: ShortcutScope.mangaReader,
        defaults: [_k(_L.enter)], searchTags: ['ui', 'overlay']),
    ShortcutAction(
        id: 'reader.autoScroll', title: 'Toggle Auto Scroll', category: _rv,
        scope: ShortcutScope.mangaReader, defaults: [_k(_L.keyA)]),
    ShortcutAction(
        id: 'reader.fullscreen', title: 'Toggle Fullscreen', category: _rv,
        scope: ShortcutScope.mangaReader, defaults: [_k(_L.keyF)]),
  ];

  // ---------------------------------------------------------- novel reader
  static const _ns = 'Scrolling';
  static const _nc = 'Chapters';
  static const _nt = 'Text';
  static const _nv = 'View & Tools';

  static final List<ShortcutAction> novel = [
    ShortcutAction(
        id: 'novel.scrollDown', title: 'Scroll Down', category: _ns,
        scope: ShortcutScope.novelReader, allowRepeat: true,
        defaults: [_k(_L.arrowDown), _k(_L.pageDown), _k(_L.space)]),
    ShortcutAction(
        id: 'novel.scrollUp', title: 'Scroll Up', category: _ns,
        scope: ShortcutScope.novelReader, allowRepeat: true,
        defaults: [_k(_L.arrowUp), _k(_L.pageUp)]),
    ShortcutAction(
        id: 'novel.scrollTop', title: 'Jump to Top', category: _ns,
        scope: ShortcutScope.novelReader, defaults: [_k(_L.home)]),
    ShortcutAction(
        id: 'novel.scrollBottom', title: 'Jump to Bottom', category: _ns,
        scope: ShortcutScope.novelReader, defaults: [_k(_L.end)]),
    ShortcutAction(
        id: 'novel.nextChapter', title: 'Next Chapter', category: _nc,
        scope: ShortcutScope.novelReader, defaults: [_k(_L.bracketRight)]),
    ShortcutAction(
        id: 'novel.prevChapter', title: 'Previous Chapter', category: _nc,
        scope: ShortcutScope.novelReader, defaults: [_k(_L.bracketLeft)]),
    ShortcutAction(
        id: 'novel.fontIncrease', title: 'Increase Font Size', category: _nt,
        scope: ShortcutScope.novelReader, allowRepeat: true,
        defaults: [_mod(_L.equal)], searchTags: ['bigger', 'zoom in']),
    ShortcutAction(
        id: 'novel.fontDecrease', title: 'Decrease Font Size', category: _nt,
        scope: ShortcutScope.novelReader, allowRepeat: true,
        defaults: [_mod(_L.minus)], searchTags: ['smaller', 'zoom out']),
    ShortcutAction(
        id: 'novel.toggleControls', title: 'Show / Hide Controls',
        category: _nv, scope: ShortcutScope.novelReader,
        defaults: [_k(_L.enter)]),
    ShortcutAction(
        id: 'novel.toggleSettings', title: 'Open / Close Reader Settings',
        category: _nv, scope: ShortcutScope.novelReader,
        defaults: [_k(_L.keyS)]),
    ShortcutAction(
        id: 'novel.toggleTts', title: 'Text-to-Speech Play / Pause',
        category: _nv, scope: ShortcutScope.novelReader,
        defaults: [_k(_L.keyT)], searchTags: ['tts', 'read aloud', 'voice']),
    ShortcutAction(
        id: 'novel.autoScroll', title: 'Toggle Auto Scroll', category: _nv,
        scope: ShortcutScope.novelReader, defaults: [_k(_L.keyA)]),
    ShortcutAction(
        id: 'novel.fullscreen', title: 'Toggle Fullscreen', category: _nv,
        scope: ShortcutScope.novelReader, defaults: [_k(_L.keyF)]),
  ];

  // ---------------------------------------------------------- media search
  static const _s = 'Search';

  static final List<ShortcutAction> search = [
    ShortcutAction(
        id: 'search.cycleMediaType', title: 'Cycle Search Media Type',
        category: _s, scope: ShortcutScope.mediaSearch,
        searchTags: ['anime', 'manga', 'novel', 'switch']),
    ShortcutAction(
        id: 'search.cycleService', title: 'Cycle Available Search Service',
        category: _s, scope: ShortcutScope.mediaSearch,
        searchTags: ['anilist', 'mal', 'simkl', 'extensions', 'tracker']),
    ShortcutAction(
        id: 'search.openFilters', title: 'Open Search Filters',
        category: _s, scope: ShortcutScope.mediaSearch,
        searchTags: ['filter', 'genres', 'sort']),
  ];

  // --------------------------------------------------------- online anime list
  static const _al = 'List Actions';

  static final List<ShortcutAction> onlineAnimeList = [
    ShortcutAction(
        id: 'animeList.openRandom', title: 'Open Random Anime/Movie Entry',
        category: _al, scope: ShortcutScope.onlineAnimeList,
        searchTags: ['anime', 'simkl', 'movie', 'shuffle']),
  ];

  static final List<ShortcutAction> onlineMangaShowsList = [
    ShortcutAction(
        id: 'mangaList.openRandom', title: 'Open Random Manga/Show Entry',
        category: _al, scope: ShortcutScope.onlineMangaShowsList,
        searchTags: ['manga', 'simkl', 'show', 'shuffle']),
  ];

  static final List<ShortcutAction> all = [
    ...global,
    ...player,
    ...manga,
    ...novel,
    ...search,
    ...onlineAnimeList,
    ...onlineMangaShowsList,
  ];

  static final Map<String, ShortcutAction> byId = {
    for (final a in all) a.id: a,
  };

  static LogicalKeyboardKey _digit(int i) => const [
        _L.digit0, _L.digit1, _L.digit2, _L.digit3, _L.digit4,
        _L.digit5, _L.digit6, _L.digit7, _L.digit8, _L.digit9,
      ][i];
}

extension on ShortcutBinding {
  ShortcutBinding withMeta() =>
      ShortcutBinding(keyId, ctrl: ctrl, alt: alt, shift: shift, meta: true);
}
