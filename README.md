<div align="center">
  <img src="assets/images/logo.png" alt="AnymeZ icon" width="140" height="140">

  <p align="center">
    <img src="https://img.shields.io/badge/platform-windows%20x64-06599d?color=white&labelColor=black&style=for-the-badge" alt="Platform: Windows x64">
    <a href="https://github.com/blackravenbackup-design/AnymeX/releases"><img src="https://img.shields.io/github/downloads/blackravenbackup-design/AnymeX/total?color=white&labelColor=black&label=Downloads&style=for-the-badge" alt="GitHub Downloads"></a>
    <a href="https://github.com/blackravenbackup-design/AnymeX/stargazers"><img src="https://img.shields.io/github/stars/blackravenbackup-design/AnymeX?color=white&labelColor=black&style=for-the-badge" alt="GitHub Stars"></a>
  </p>
</div>

# AnymeZ: Windows Tracking Client

**AnymeZ** is a Windows-focused fork of [AnymeX](https://github.com/RyanYuuki/AnymeX) built with Flutter. It tracks anime, manga, and novels through [AniList](https://anilist.co/) and [MyAnimeList](https://myanimelist.net/), and tracks movies and TV shows through [Simkl](https://simkl.com/) and [Trakt](https://trakt.tv/).

> [!IMPORTANT]
> **AnymeZ is a tracking tool only.** It does not host, provide, distribute, or endorse any streaming content, media files, or third-party extensions.
>
> Users are responsible for how they use the app and any third-party services or extensions they interact with, and for complying with copyright and intellectual property laws. AnymeZ integrates only with the official APIs of supported tracking services (AniList, MyAnimeList, Simkl, and Trakt). Legal inquiries, including DMCA claims, must be directed to the relevant third-party services rather than AnymeZ or its maintainers. The app is provided as-is without warranties.
>
> By using AnymeZ, you agree to the [Terms of Service and Disclaimer](./TOS.md).

## Downloads

<div align="center">
  <p>
    <a href="https://github.com/blackravenbackup-design/AnymeX/releases/latest"><img src="https://img.shields.io/github/v/release/blackravenbackup-design/AnymeX?color=white&labelColor=black&display_name=tag&style=for-the-badge&label=Latest%20Release" alt="Latest Release"></a>
  </p>
</div>

See the [Installation Guide](./INSTALLATION.md) for portable ZIP and installer steps, Windows requirements, and local data paths.

## Preview

<p align="center">
  <img src="github_assets/desktop/preview_1.png" width="100%" alt="Desktop interface preview from upstream AnymeX">
  <br>
  <sub>Desktop interface preview from upstream AnymeX. Updated AnymeZ screenshots will be added after the next release.</sub>
</p>

## Windows Features

Beyond upstream AnymeX tracking and reader features, this fork targets Windows x64 and adds:

- In-player clip recorder (`[` and `]` to set IN and OUT markers) with lossless FFmpeg copy, burned-subtitle Share Mode, and `yt-dlp` section fallback
- AnymeX Downloader backed by external `yt-dlp` for direct MKV/MP4 downloads, multi-audio preservation, separate/soft/hard subtitles, full-season range slider, a unified Downloads tab, and a floating progress pill
- Local downloaded media hub with cover and metadata matching, search, sorting, and a Fix Match dialog
- Video shader options including Anime4K Ultra, a bilateral denoise pre-pass, and D3D11-compatible upscalers (`ArtCNN`, `CuNNy`, `FSRCNNX`, `RAVU`, `KrigBilateral`, and `SSimDownscaler`)
- Offline-first AniList and MyAnimeList sync queue with automatic retry and conflict checks
- 30-second background next-episode preloader
- Desktop mini-player (PiP) when leaving the player screen
- Browser-style Back/Forward navigation history, mouse side-button navigation, and a pinned sidebar Settings button
- Header-aware subtitle fetching, UTF-8/Latin-1/WebVTT normalization, English-first track ranking, and automatic subtitle on/off policy by audio language
- In-player provider switcher that keeps playback position and auto-scrolls the Episodes drawer and Watch tab
- Watch tab jump controls (Go to Top, Go to EP modal, Go to Bottom)
- Global default and backup server preferences with one-shot automatic fallback on stream open errors
- Light, OLED, and Liquid Mode fixes, faithful custom and monochrome colors, and a 50% to 150% theme brightness slider

## Documentation

- [Installation Guide](./INSTALLATION.md) for Windows setup and requirements
- [Development Guide](./DEVELOPMENT.md) for building from source and running the Windows GitHub Actions workflow
- [Terms of Service and Privacy Statement](./TOS.md)

## Upstream Credits & Community

AnymeZ builds directly on [AnymeX](https://github.com/RyanYuuki/AnymeX) by Ryan Yuuki and its contributors. You can support the upstream project and join its community channels below:

<a href="https://ko-fi.com/ryanyuuki7" target="_blank"><img height="36" style="border:0px;height:36px;" src="https://storage.ko-fi.com/cdn/kofi1.png?v=3" border="0" alt="Support upstream AnymeX on Ko-fi"></a>

- Upstream repository: [RyanYuuki/AnymeX](https://github.com/RyanYuuki/AnymeX)
- Discord: [discord.gg/GKVvSyXDUD](https://discord.gg/GKVvSyXDUD)
- Telegram: [t.me/AnymeX_Discussion](https://t.me/AnymeX_Discussion)
- Reddit: [r/AnymeX_](https://www.reddit.com/r/AnymeX_/)

<a href="https://github.com/RyanYuuki/AnymeX/graphs/contributors">
  <img alt="Upstream AnymeX contributors" src="https://img.shields.io/github/contributors/RyanYuuki/AnymeX?style=flat-square&label=Upstream%20Contributors&labelColor=%230f1318&color=%230f1318">
</a>
<br>
<a href="https://github.com/RyanYuuki/AnymeX/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=RyanYuuki/AnymeX" alt="Upstream AnymeX Contributors">
</a>

## Trakt Notice

AnymeZ uses Trakt but is not endorsed or certified by Trakt.

## License

AnymeZ is licensed under the MIT License, keeping the original AnymeX copyright notice (`Ryan _`). See [LICENSE.md](./LICENSE.md) for the full text.
