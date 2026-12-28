# Development Setup Guide (Windows)

AnymeZ is a Windows-only fork of AnymeX built with Flutter. Android, iOS, Linux, macOS, and web targets have been removed from this fork.

## Prerequisites

- **Windows 10 or Windows 11 (x64)** with **Developer Mode** enabled (required for Flutter plugin symlinks)
- **Flutter SDK `3.50.4`** (stable) from [docs.flutter.dev/get-started/install](https://docs.flutter.dev/get-started/install). Note that `.fvmrc` in the upstream repo is stale; use Flutter `3.50.x` to satisfy `pubspec.lock`.
- **Visual Studio 2022 or Build Tools 2022** with the **Desktop development with C++** workload
- **NuGet** (`Microsoft.NuGet`, required by `flutter_tts`)
- **Inno Setup 6** from [jrsoftware.org/isinfo.php](https://jrsoftware.org/isinfo.php) (only needed if you want to build the Windows installer)

## Environment file (`.env`)

Flutter fails to bundle assets if `.env` is missing. Create `.env` in the repository root before running or building:

```env
AL_CLIENT_ID=0
AL_CLIENT_SECRET=0
SIMKL_CLIENT_ID=0
SIMKL_CLIENT_SECRET=0
MAL_CLIENT_ID=0
MAL_CLIENT_SECRET=0
CALLBACK_SCHEME=anymex://callback
COMMENTS_BASE_URL=http://anymex.duckdns.org:8000/functions/v1
```

Stubbed zeros let the app compile and run locally. To enable account logins, register your own OAuth apps on AniList, MyAnimeList, or Simkl using the redirect URL `anymex://callback` and fill in the keys locally. Never commit `.env`.

## Run locally

```powershell
flutter pub get
flutter run -d windows
```

## Build a Windows release

```powershell
flutter build windows --release
```

The compiled app bundle is written to `build\windows\x64\runner\Release\`.

To build an installer with Inno Setup 6:

```powershell
dart run inno_bundle:build --release
```

### Optional external tools for portable releases

The Windows downloader, clip recorder, and extra upscaler shaders look for these optional files (missing files are handled gracefully):

- `ffmpeg.exe` in `bin\` beside the executable (or configured in **Settings > Downloads**)
- `yt-dlp.exe` (with `_internal\`) in `yt-dlp\` beside the executable (or configured in **Settings > Downloads**)
- D3D11-compatible `.glsl` / `.hook` shaders in `Documents\AnymeX\Shaders\` (or the path configured in Settings)

## Build with GitHub Actions

The **Build and Release AnymeZ (Windows)** workflow (`.github/workflows/build.yml`) builds only Windows x64, produces `AnymeZ-Windows.zip` and an Inno Setup installer, and creates a GitHub Release when triggered by a `v*` tag.

1. In your fork on GitHub, open the **Actions** tab and enable workflows.
2. Add any needed repository secrets under **Settings > Secrets and variables > Actions**:
   - `AL_CLIENT_ID`, `AL_CLIENT_SECRET` (AniList login)
   - `MAL_CLIENT_ID`, `MAL_CLIENT_SECRET` (MyAnimeList login)
   - `SIMKL_CLIENT_ID`, `SIMKL_CLIENT_SECRET` (Simkl login)
   - `CALLBACK_SCHEME`, `COMMENTS_BASE_URL` (same values as `.env`)
   - Missing login secrets simply leave those logins disabled; the Windows build still succeeds.
3. Push a version tag like `v3.2.3-win.1`, or trigger **Actions > Build and Release AnymeZ (Windows) > Run workflow**.

## Troubleshooting

Run `flutter doctor` first to verify Flutter, Visual Studio C++ tooling, and Windows Developer Mode. If MSBuild reports locked DLLs while rebuilding, close any running instance of the app first.

## Community

For general AnymeX questions and upstream discussions, see the Discord and Telegram links in [README.md](./README.md#upstream-credits--community).
