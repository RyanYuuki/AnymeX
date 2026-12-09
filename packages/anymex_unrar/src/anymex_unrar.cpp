#include "unrar/rar.hpp"
#include "anymex_unrar.h"

#include <algorithm>
#include <cctype>
#include <cstdio>
#include <cstring>
#include <map>
#include <string>
#include <vector>

namespace {

#ifdef _WIN_ALL
std::wstring utf8_to_wide(const char* utf8) {
  if (utf8 == nullptr || *utf8 == '\0') return std::wstring();
  int len = MultiByteToWideChar(CP_UTF8, 0, utf8, -1, nullptr, 0);
  if (len <= 0) return std::wstring();
  std::wstring out(static_cast<size_t>(len - 1), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8, -1, &out[0], len);
  return out;
}
#endif

void append_utf8_codepoint(std::string& out, uint32_t cp) {
  if (cp <= 0x7F) {
    out.push_back(static_cast<char>(cp));
  } else if (cp <= 0x7FF) {
    out.push_back(static_cast<char>(0xC0 | ((cp >> 6) & 0x1F)));
    out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
  } else if (cp <= 0xFFFF) {
    out.push_back(static_cast<char>(0xE0 | ((cp >> 12) & 0x0F)));
    out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
    out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
  } else {
    out.push_back(static_cast<char>(0xF0 | ((cp >> 18) & 0x07)));
    out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
    out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
    out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
  }
}

std::string wide_to_utf8(const wchar_t* wstr) {
  if (wstr == nullptr || *wstr == L'\0') return std::string();
  std::string out;
  for (size_t i = 0; wstr[i] != 0; ++i) {
    uint32_t cp = static_cast<uint32_t>(wstr[i]);
    if (sizeof(wchar_t) == 2 && cp >= 0xD800 && cp <= 0xDBFF && wstr[i + 1] != 0) {
      uint32_t low = static_cast<uint32_t>(wstr[i + 1]);
      if (low >= 0xDC00 && low <= 0xDFFF) {
        cp = 0x10000 + (((cp - 0xD800) << 10) | (low - 0xDC00));
        ++i;
      }
    }
    append_utf8_codepoint(out, cp);
  }
  return out;
}

std::string header_entry_name(const RARHeaderDataEx& hdr) {
  if (hdr.FileNameW[0] != 0) {
    std::string w = wide_to_utf8(hdr.FileNameW);
    if (!w.empty()) return w;
  }
  return std::string(hdr.FileName);
}

std::string to_lower_ascii(std::string s) {
  for (size_t i = 0; i < s.size(); ++i) {
    s[i] = static_cast<char>(std::tolower(static_cast<unsigned char>(s[i])));
  }
  return s;
}

std::string extract_extension_lower(const std::string& path) {
  size_t slash = path.find_last_of("/\\");
  size_t dot = path.find_last_of('.');
  if (dot == std::string::npos) return std::string();
  if (slash != std::string::npos && dot < slash) return std::string();
  return to_lower_ascii(path.substr(dot));
}

bool is_hidden_entry(const std::string& raw_path) {
  std::string norm = raw_path;
  std::replace(norm.begin(), norm.end(), '\\', '/');
  size_t slash = norm.find_last_of('/');
  std::string base = (slash == std::string::npos) ? norm : norm.substr(slash + 1);
  if (base.empty() || base[0] == '.') return true;
  if (norm.find("/__MACOSX/") != std::string::npos ||
      norm.compare(0, 9, "__MACOSX/") == 0) {
    return true;
  }
  return false;
}

bool is_image_entry(const RARHeaderDataEx& hdr, const std::string& name) {
  if ((hdr.Flags & RHDF_DIRECTORY) != 0) return false;
  if (is_hidden_entry(name)) return false;
  std::string ext = extract_extension_lower(name);
  return ext == ".jpg" || ext == ".jpeg" || ext == ".png" ||
         ext == ".webp" || ext == ".gif" || ext == ".bmp";
}

bool natural_less(const std::string& a, const std::string& b) {
  size_t ia = 0;
  size_t ib = 0;
  while (ia < a.size() && ib < b.size()) {
    bool da = std::isdigit(static_cast<unsigned char>(a[ia])) != 0;
    bool db = std::isdigit(static_cast<unsigned char>(b[ib])) != 0;
    if (da && db) {
      size_t za = ia;
      while (za < a.size() && a[za] == '0') ++za;
      size_t ea = za;
      while (ea < a.size() && std::isdigit(static_cast<unsigned char>(a[ea]))) ++ea;

      size_t zb = ib;
      while (zb < b.size() && b[zb] == '0') ++zb;
      size_t eb = zb;
      while (eb < b.size() && std::isdigit(static_cast<unsigned char>(b[eb]))) ++eb;

      size_t la = ea - za;
      size_t lb = eb - zb;
      if (la != lb) return la < lb;
      for (size_t k = 0; k < la; ++k) {
        if (a[za + k] != b[zb + k]) return a[za + k] < b[zb + k];
      }
      if ((ea - ia) != (eb - ib)) return (ea - ia) < (eb - ib);
      ia = ea;
      ib = eb;
    } else {
      unsigned char ca = static_cast<unsigned char>(
          std::tolower(static_cast<unsigned char>(a[ia])));
      unsigned char cb = static_cast<unsigned char>(
          std::tolower(static_cast<unsigned char>(b[ib])));
      if (ca != cb) return ca < cb;
      ++ia;
      ++ib;
    }
  }
  return a.size() < b.size();
}

FILE* open_file_wb_utf8(const std::string& path_utf8) {
#ifdef _WIN_ALL
  std::wstring wpath = utf8_to_wide(path_utf8.c_str());
  if (wpath.empty()) return nullptr;
  return _wfopen(wpath.c_str(), L"wb");
#else
  return std::fopen(path_utf8.c_str(), "wb");
#endif
}

struct StreamWriteContext {
  FILE* active_file = nullptr;
  bool write_error = false;
};

int CALLBACK unrar_stream_callback(UINT msg, LPARAM user_data, LPARAM p1, LPARAM p2) {
  auto* ctx = reinterpret_cast<StreamWriteContext*>(user_data);
  if (msg == UCM_PROCESSDATA) {
    if (ctx == nullptr || ctx->active_file == nullptr) {
      return 1;
    }
    const size_t size = p2 > 0 ? static_cast<size_t>(p2) : 0;
    if (size > 0) {
      const size_t written =
          std::fwrite(reinterpret_cast<const void*>(p1), 1, size, ctx->active_file);
      if (written != size) {
        ctx->write_error = true;
        return -1;
      }
    }
    return 1;
  }
  if (msg == UCM_NEEDPASSWORD || msg == UCM_NEEDPASSWORDW ||
      msg == UCM_CHANGEVOLUME || msg == UCM_CHANGEVOLUMEW) {
    return -1;
  }
  return 1;
}

HANDLE open_rar_archive(
    const char* archive_path_utf8,
    unsigned int open_mode,
    StreamWriteContext* ctx,
#ifdef _WIN_ALL
    std::wstring& wide_holder,
#endif
    int* out_open_result) {
  RAROpenArchiveDataEx arc_data;
  std::memset(&arc_data, 0, sizeof(arc_data));
#ifdef _WIN_ALL
  wide_holder = utf8_to_wide(archive_path_utf8);
  arc_data.ArcNameW = const_cast<wchar_t*>(wide_holder.c_str());
#else
  arc_data.ArcName = const_cast<char*>(archive_path_utf8);
#endif
  arc_data.OpenMode = open_mode;
  arc_data.OpFlags = ROADOF_KEEPBROKEN;
  if (ctx != nullptr) {
    arc_data.Callback = unrar_stream_callback;
    arc_data.UserData = reinterpret_cast<LPARAM>(ctx);
  }
  HANDLE hArc = RAROpenArchiveEx(&arc_data);
  if (out_open_result != nullptr) {
    *out_open_result = static_cast<int>(arc_data.OpenResult);
  }
  return hArc;
}

struct ImageCandidate {
  size_t orig_index;
  std::string name;
};

int collect_sorted_image_candidates(
    const char* archive_path_utf8,
    std::vector<ImageCandidate>& out_candidates) {
  out_candidates.clear();
  int open_res = ERAR_SUCCESS;
#ifdef _WIN_ALL
  std::wstring wide_holder;
#endif
  StreamWriteContext dummy_ctx;
  HANDLE hArc = open_rar_archive(
      archive_path_utf8,
      RAR_OM_LIST,
      &dummy_ctx,
#ifdef _WIN_ALL
      wide_holder,
#endif
      &open_res);
  if (hArc == nullptr || open_res != ERAR_SUCCESS) {
    if (hArc != nullptr) RARCloseArchive(hArc);
    return open_res != ERAR_SUCCESS ? -open_res : -1;
  }

  RARHeaderDataEx hdr;
  size_t index = 0;
  int read_res = ERAR_SUCCESS;
  while (true) {
    std::memset(&hdr, 0, sizeof(hdr));
    read_res = RARReadHeaderEx(hArc, &hdr);
    if (read_res != ERAR_SUCCESS) break;

    std::string entry_name = header_entry_name(hdr);
    if (is_image_entry(hdr, entry_name)) {
      out_candidates.push_back(ImageCandidate{index, entry_name});
    }

    int proc_res = RARProcessFile(hArc, RAR_SKIP, nullptr, nullptr);
    if (proc_res != ERAR_SUCCESS) {
      read_res = proc_res;
      break;
    }
    ++index;
  }

  RARCloseArchive(hArc);
  if (read_res != ERAR_END_ARCHIVE && read_res != ERAR_SUCCESS) {
    return -read_res;
  }

  std::sort(out_candidates.begin(), out_candidates.end(),
            [](const ImageCandidate& lhs, const ImageCandidate& rhs) {
              return natural_less(lhs.name, rhs.name);
            });
  return 0;
}

std::string join_path_utf8(const char* dir_utf8, const std::string& file_name) {
  std::string dir(dir_utf8 ? dir_utf8 : "");
  if (dir.empty()) return file_name;
  char last = dir[dir.size() - 1];
  if (last != '/' && last != '\\') {
#ifdef _WIN_ALL
    dir.push_back('\\');
#else
    dir.push_back('/');
#endif
  }
  return dir + file_name;
}

}  // namespace

extern "C" {

ANYMEX_UNRAR_EXPORT int32_t anymex_unrar_extract_cover(
    const char* archive_path_utf8,
    const char* target_cover_path_utf8) {
  if (archive_path_utf8 == nullptr || target_cover_path_utf8 == nullptr) {
    return -1;
  }

  std::vector<ImageCandidate> candidates;
  int list_rc = collect_sorted_image_candidates(archive_path_utf8, candidates);
  if (list_rc != 0) return list_rc;
  if (candidates.empty()) return -2;

  const size_t target_index = candidates.front().orig_index;
  StreamWriteContext ctx;
  int open_res = ERAR_SUCCESS;
#ifdef _WIN_ALL
  std::wstring wide_holder;
#endif
  HANDLE hArc = open_rar_archive(
      archive_path_utf8,
      RAR_OM_EXTRACT,
      &ctx,
#ifdef _WIN_ALL
      wide_holder,
#endif
      &open_res);
  if (hArc == nullptr || open_res != ERAR_SUCCESS) {
    if (hArc != nullptr) RARCloseArchive(hArc);
    return open_res != ERAR_SUCCESS ? -open_res : -1;
  }

  RARHeaderDataEx hdr;
  size_t index = 0;
  int result = -3;
  while (true) {
    std::memset(&hdr, 0, sizeof(hdr));
    int read_res = RARReadHeaderEx(hArc, &hdr);
    if (read_res != ERAR_SUCCESS) {
      if (read_res != ERAR_END_ARCHIVE) result = -read_res;
      break;
    }

    if (index == target_index) {
      ctx.active_file = open_file_wb_utf8(target_cover_path_utf8);
      if (ctx.active_file == nullptr) {
        result = -4;
        break;
      }
      int proc_res = RARProcessFile(hArc, RAR_TEST, nullptr, nullptr);
      std::fclose(ctx.active_file);
      ctx.active_file = nullptr;
      if (ctx.write_error || (proc_res != ERAR_SUCCESS && proc_res != ERAR_BAD_DATA)) {
        result = proc_res != ERAR_SUCCESS ? -proc_res : -5;
      } else {
        result = 0;
      }
      break;
    }

    int skip_res = RARProcessFile(hArc, RAR_SKIP, nullptr, nullptr);
    if (skip_res != ERAR_SUCCESS) {
      result = -skip_res;
      break;
    }
    ++index;
  }

  RARCloseArchive(hArc);
  return result;
}

ANYMEX_UNRAR_EXPORT int32_t anymex_unrar_extract_images(
    const char* archive_path_utf8,
    const char* dest_dir_utf8) {
  if (archive_path_utf8 == nullptr || dest_dir_utf8 == nullptr) {
    return -1;
  }

  std::vector<ImageCandidate> candidates;
  int list_rc = collect_sorted_image_candidates(archive_path_utf8, candidates);
  if (list_rc != 0) return list_rc;
  if (candidates.empty()) return 0;

  std::map<size_t, std::string> index_to_path;
  for (size_t i = 0; i < candidates.size(); ++i) {
    std::string ext = extract_extension_lower(candidates[i].name);
    if (ext.empty()) ext = ".jpg";
    char buf[64];
    std::snprintf(buf, sizeof(buf), "page_%04zu%s", i, ext.c_str());
    index_to_path[candidates[i].orig_index] = join_path_utf8(dest_dir_utf8, buf);
  }

  StreamWriteContext ctx;
  int open_res = ERAR_SUCCESS;
#ifdef _WIN_ALL
  std::wstring wide_holder;
#endif
  HANDLE hArc = open_rar_archive(
      archive_path_utf8,
      RAR_OM_EXTRACT,
      &ctx,
#ifdef _WIN_ALL
      wide_holder,
#endif
      &open_res);
  if (hArc == nullptr || open_res != ERAR_SUCCESS) {
    if (hArc != nullptr) RARCloseArchive(hArc);
    return open_res != ERAR_SUCCESS ? -open_res : -1;
  }

  RARHeaderDataEx hdr;
  size_t index = 0;
  int32_t extracted = 0;
  int32_t error_code = 0;

  while (true) {
    std::memset(&hdr, 0, sizeof(hdr));
    int read_res = RARReadHeaderEx(hArc, &hdr);
    if (read_res != ERAR_SUCCESS) {
      if (read_res != ERAR_END_ARCHIVE) {
        error_code = -read_res;
      }
      break;
    }

    auto it = index_to_path.find(index);
    if (it != index_to_path.end()) {
      ctx.active_file = open_file_wb_utf8(it->second);
      if (ctx.active_file == nullptr) {
        error_code = -4;
        break;
      }
      int proc_res = RARProcessFile(hArc, RAR_TEST, nullptr, nullptr);
      std::fclose(ctx.active_file);
      ctx.active_file = nullptr;
      if (ctx.write_error) {
        error_code = -5;
        break;
      }
      if (proc_res != ERAR_SUCCESS && proc_res != ERAR_BAD_DATA) {
        error_code = -proc_res;
        break;
      }
      ++extracted;
      if (extracted == static_cast<int32_t>(index_to_path.size())) {
        break;
      }
    } else {
      int skip_res = RARProcessFile(hArc, RAR_SKIP, nullptr, nullptr);
      if (skip_res != ERAR_SUCCESS) {
        error_code = -skip_res;
        break;
      }
    }
    ++index;
  }

  RARCloseArchive(hArc);
  return error_code != 0 ? error_code : extracted;
}

}  // extern "C"
