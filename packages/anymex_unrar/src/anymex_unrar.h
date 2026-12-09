#ifndef ANYMEX_UNRAR_H
#define ANYMEX_UNRAR_H

#include <stdint.h>

#if defined(_WIN32)
#define ANYMEX_UNRAR_EXPORT __declspec(dllexport)
#else
#define ANYMEX_UNRAR_EXPORT __attribute__((visibility("default"))) __attribute__((used))
#endif

#ifdef __cplusplus
extern "C" {
#endif

/// Extracts the naturally-first image entry inside [archive_path_utf8]
/// directly to [target_cover_path_utf8].
/// Returns 0 on success, negative error code on failure.
ANYMEX_UNRAR_EXPORT int32_t anymex_unrar_extract_cover(
    const char* archive_path_utf8,
    const char* target_cover_path_utf8);

/// Extracts all non-hidden image entries inside [archive_path_utf8] into
/// [dest_dir_utf8] as naturally sorted `page_0000.<ext>` files.
/// Returns number of extracted pages (>= 0) on success, negative error code on failure.
ANYMEX_UNRAR_EXPORT int32_t anymex_unrar_extract_images(
    const char* archive_path_utf8,
    const char* dest_dir_utf8);

#ifdef __cplusplus
}
#endif

#endif // ANYMEX_UNRAR_H
