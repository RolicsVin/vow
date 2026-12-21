#include "anti_tamper.h"
#include "sha256.h"

#include <algorithm>
#include <filesystem>
#include <utility>
#include <vector>

#if defined(_WIN32)
#include <windows.h>
#elif defined(__linux__)
#include <climits>
#include <dlfcn.h>
#include <unistd.h>
#endif

namespace godot_rp {

#if defined(_WIN32)
namespace {
// Путь к модулю в UTF-8 (nullptr - исполняемый файл процесса)
// Используется только W-версия WinAPI: A-версия отдаёт путь в ANSI-кодировке,
// из-за чего кириллица ломает разбор пути и процесс аварийно завершается
std::string module_path_utf8(HMODULE module) {
    // 32768 - максимальная длина пути в Windows, включая длинные пути
    std::vector<wchar_t> wide(32768);
    DWORD len = GetModuleFileNameW(module, wide.data(), static_cast<DWORD>(wide.size()));
    if (len == 0 || len >= wide.size()) {
        return std::string();
    }

    // Сначала узнаём нужный размер: кириллица в UTF-8 занимает 2 байта на символ
    int size = WideCharToMultiByte(CP_UTF8, 0, wide.data(), static_cast<int>(len), nullptr, 0, nullptr, nullptr);
    if (size <= 0) {
        return std::string();
    }
    std::string utf8(static_cast<size_t>(size), '\0');
    if (WideCharToMultiByte(CP_UTF8, 0, wide.data(), static_cast<int>(len), &utf8[0], size, nullptr, nullptr) != size) {
        return std::string();
    }
    return utf8;
}
} // namespace
#endif

std::string AntiTamper::hash_file(const std::string &path) {
    return SHA256::hash_file(path);
}

std::string AntiTamper::get_executable_path() {
#if defined(_WIN32)
    return module_path_utf8(nullptr);

#elif defined(__linux__)
    char path[PATH_MAX] = { 0 };
    ssize_t len = readlink("/proc/self/exe", path, sizeof(path) - 1);
    if (len <= 0) {
        return std::string();
    }
    return std::string(path, static_cast<size_t>(len));

#else
    return std::string();
#endif
}

std::string AntiTamper::hash_self_executable() {
    std::string path = get_executable_path();
    if (path.empty()) {
        return std::string();
    }
    return SHA256::hash_file(path);
}

namespace {
// Any function defined in this translation unit works as the "address
// inside this module" anchor - its own identity doesn't matter, only
// which .dll/.so it lives in.
void anchor_in_this_module() {}
} // namespace

std::string AntiTamper::get_own_module_path() {
#if defined(_WIN32)
    HMODULE this_module = nullptr;
    if (!GetModuleHandleExW(
                GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                reinterpret_cast<LPCWSTR>(&anchor_in_this_module),
                &this_module)) {
        return std::string();
    }
    return module_path_utf8(this_module);

#elif defined(__linux__)
    Dl_info info;
    if (dladdr(reinterpret_cast<void *>(&anchor_in_this_module), &info) == 0 || !info.dli_fname) {
        return std::string();
    }
    return std::string(info.dli_fname);

#else
    return std::string();
#endif
}

std::string AntiTamper::hash_own_module() {
    std::string path = get_own_module_path();
    if (path.empty()) {
        return std::string();
    }
    return SHA256::hash_file(path);
}

std::string AntiTamper::hash_directory(const std::string &dir_path) {
    namespace fs = std::filesystem;

    // dir_path arrives as UTF-8 (Godot's String::utf8()). On Windows,
    // fs::path(const std::string&) assumes the current ANSI codepage,
    // not UTF-8, so a path containing e.g. Cyrillic characters would be
    // silently misinterpreted and fs::exists() below would report it as
    // missing. fs::u8path() tells the standard library the bytes are
    // UTF-8 and converts them to the native (wide, on Windows)
    // representation correctly - matching what SHA256::hash_file()
    // already does for individual files.
    std::error_code ec;
    fs::path root = fs::u8path(dir_path);
    if (!fs::exists(root, ec) || ec || !fs::is_directory(root, ec) || ec) {
        return std::string();
    }

    std::vector<std::pair<std::string, std::string>> entries; // (relative_path, file_hash)

    fs::recursive_directory_iterator it(root, fs::directory_options::skip_permission_denied, ec);
    fs::recursive_directory_iterator end;
    for (; !ec && it != end; it.increment(ec)) {
        std::error_code is_file_ec;
        if (!it->is_regular_file(is_file_ec) || is_file_ec) {
            continue;
        }

        std::error_code rel_ec;
        fs::path rel = fs::relative(it->path(), root, rel_ec);
        if (rel_ec) {
            return std::string();
        }

        // Pass the fs::path straight through (no narrow-string round
        // trip): it->path() is already a correctly-encoded native path
        // from the iterator. Converting it with .string() would encode
        // it using the system ANSI codepage, which SHA256::hash_file()
        // would then mis-interpret as UTF-8 via u8path() - garbling any
        // non-ASCII (e.g. Cyrillic) path segment all over again.
        std::string file_hash = SHA256::hash_file(it->path());
        if (file_hash.empty()) {
            // Unreadable file inside the tree - treat the whole
            // directory as unverifiable rather than silently skipping it.
            return std::string();
        }

        // Именно UTF-8: generic_string() в Windows переводит имя в ANSI-кодировку,
        // и хеш каталога зависит от языка системы (или вылетает исключение)
        const auto rel_utf8 = rel.generic_u8string();
        entries.emplace_back(std::string(rel_utf8.begin(), rel_utf8.end()), file_hash);
    }
    if (ec) {
        return std::string();
    }

    if (entries.empty()) {
        return std::string();
    }

    std::sort(entries.begin(), entries.end(),
            [](const std::pair<std::string, std::string> &a, const std::pair<std::string, std::string> &b) {
                return a.first < b.first;
            });

    std::string canonical;
    for (const auto &entry : entries) {
        canonical += entry.first;
        canonical += ':';
        canonical += entry.second;
        canonical += '\n';
    }

    return SHA256::hash_bytes(reinterpret_cast<const uint8_t *>(canonical.data()), canonical.size());
}

} //namespace godot_rp
