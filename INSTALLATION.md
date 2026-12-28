# Installation Guide for AnymeZ (Windows)

AnymeZ targets **Windows 10 and Windows 11 (x64)**.

## Download options

Get the latest build from [GitHub Releases](https://github.com/blackravenbackup-design/AnymeX/releases/latest):

| Package | When to use it |
| --- | --- |
| **Windows Portable (ZIP)** | Extract anywhere and run without installing. Keep all DLLs and subfolders (`data\`, `bin\`, `yt-dlp\`, `Shaders\` if included) together. |
| **Windows Installer (`.exe`)** | Standard setup wizard that installs AnymeZ and creates shortcuts. |

## Quick start (portable ZIP)

1. Download the Windows ZIP archive from the latest release.
2. Extract the entire archive to a regular folder (do not launch the app from inside the ZIP viewer).
3. Run `anymex.exe` inside the extracted folder.

## Requirements

- Windows 10 or Windows 11 (x64)
- Microsoft Visual C++ 2015 to 2022 Redistributable (x64)
- Microsoft Edge WebView2 Runtime (already installed on most Windows 10/11 systems)

## Local data

AnymeZ stores settings, tracking tokens, history, and optional local files inside your Windows user profile (`Documents\AnymeX\` and `%APPDATA%`).

## Other platforms and package managers

This fork focuses on Windows x64 builds only. For Android, iOS, Linux, macOS, Scoop, or Chocolatey packages, use upstream [AnymeX](https://github.com/RyanYuuki/AnymeX).
