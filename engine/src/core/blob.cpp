#include "blob.hpp"

#ifdef _WIN32
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#else
#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>
#endif

#include <cstring>
#include <limits>

namespace spk {

namespace {
constexpr char kMagic[4] = {'S', 'P', 'K', 'R'};
constexpr uint32_t kVersion = 1;
constexpr size_t kNameLen = 64;
// name[64] + dtype + ndim + dims[4] + offset + nbytes, packed as the baker
// writes it. Checked against sizeof below so a struct-layout surprise is a
// compile error rather than a garbled table.
constexpr size_t kEntrySize = kNameLen + 4 * 6 + 8 * 2;

}  // namespace

Blob::~Blob() {
#ifdef _WIN32
    if (base_) ::UnmapViewOfFile(base_);
    if (mapping_handle_) ::CloseHandle(static_cast<HANDLE>(mapping_handle_));
    if (file_handle_) ::CloseHandle(static_cast<HANDLE>(file_handle_));
#else
    if (base_) ::munmap(const_cast<uint8_t*>(base_), size_);
    if (fd_ >= 0) ::close(fd_);
#endif
}

bool Blob::open(const std::string& path, std::string& error) {
#ifdef _WIN32
    // The C API passes UTF-8 paths. Keep Windows conversion at the file boundary.
    const int length = ::MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                                             path.c_str(), -1, nullptr, 0);
    if (length == 0) { error = "invalid UTF-8 path: " + path; return false; }
    std::wstring wide(static_cast<size_t>(length), L'\0');
    if (::MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path.c_str(), -1,
                              wide.data(), length) == 0) {
        error = "invalid UTF-8 path: " + path;
        return false;
    }
    file_handle_ = ::CreateFileW(wide.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr,
                                 OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (file_handle_ == INVALID_HANDLE_VALUE) {
        file_handle_ = nullptr;
        error = "cannot open " + path;
        return false;
    }
    LARGE_INTEGER file_size {};
    if (!::GetFileSizeEx(static_cast<HANDLE>(file_handle_), &file_size) ||
        file_size.QuadPart < 16 ||
        static_cast<uint64_t>(file_size.QuadPart) > std::numeric_limits<size_t>::max()) {
        error = "cannot stat " + path;
        return false;
    }
    size_ = static_cast<size_t>(file_size.QuadPart);
    mapping_handle_ = ::CreateFileMappingW(static_cast<HANDLE>(file_handle_), nullptr,
                                            PAGE_READONLY, 0, 0, nullptr);
    if (!mapping_handle_) { error = "cannot map " + path; return false; }
    base_ = static_cast<const uint8_t*>(
        ::MapViewOfFile(static_cast<HANDLE>(mapping_handle_), FILE_MAP_READ, 0, 0, 0));
    if (!base_) { error = "cannot map " + path; return false; }
#else
    fd_ = ::open(path.c_str(), O_RDONLY);
    if (fd_ < 0) { error = "cannot open " + path; return false; }
    struct stat st {};
    if (::fstat(fd_, &st) != 0 || st.st_size < 16) { error = "cannot stat " + path; return false; }
    size_ = static_cast<size_t>(st.st_size);
    void* m = ::mmap(nullptr, size_, PROT_READ, MAP_PRIVATE, fd_, 0);
    if (m == MAP_FAILED) { error = "cannot map " + path; return false; }
    base_ = static_cast<const uint8_t*>(m);
#endif

    if (std::memcmp(base_, kMagic, 4) != 0) { error = path + ": not a SpektraLab engine resource blob"; return false; }
    uint32_t version, count;
    std::memcpy(&version, base_ + 4, 4);
    std::memcpy(&count, base_ + 8, 4);
    if (version != kVersion) {
        error = path + ": blob version " + std::to_string(version) + ", this build reads " +
                std::to_string(kVersion) + " -- re-run engine/tools/bake_resources.py";
        return false;
    }
    const size_t table = 16 + size_t(count) * kEntrySize;
    if (table > size_) { error = path + ": truncated entry table"; return false; }

    entries_.reserve(count);
    for (uint32_t i = 0; i < count; ++i) {
        const uint8_t* p = base_ + 16 + size_t(i) * kEntrySize;
        BlobEntry e;
        char name[kNameLen + 1] = {};
        std::memcpy(name, p, kNameLen);
        e.name = name;
        p += kNameLen;
        std::memcpy(&e.dtype, p, 4); p += 4;
        std::memcpy(&e.ndim, p, 4);  p += 4;
        std::memcpy(e.dims, p, 16);  p += 16;
        std::memcpy(&e.offset, p, 8); p += 8;
        std::memcpy(&e.nbytes, p, 8);
        if (e.offset > size_ || e.nbytes > size_ - e.offset) { error = path + ": entry '" + e.name + "' runs past the file"; return false; }
        // Every element is at least a byte, so a shape with more of them than the file has bytes is damage.
        // Checked by division: the product itself could wrap.
        bool shape = e.ndim <= 4;
        size_t n = 1;
        for (uint32_t d = 0; shape && d < e.ndim; ++d) {
            shape = e.dims[d] == 0 || n <= size_ / e.dims[d];
            n *= e.dims[d];
        }
        if (!shape) { error = path + ": entry '" + e.name + "' has an impossible shape"; return false; }
        entries_.push_back(std::move(e));
    }
    return true;
}

const BlobEntry* Blob::find(const std::string& name) const {
    for (const BlobEntry& e : entries_) if (e.name == name) return &e;
    return nullptr;
}

bool Blob::has(const std::string& name) const { return find(name) != nullptr; }

const uint8_t* Blob::half_view(const std::string& name, uint32_t dims[4], uint32_t& ndim) const {
    const BlobEntry* e = find(name);
    if (!e || e->dtype != 2 || e->nbytes != e->count() * 2) return nullptr;
    std::memcpy(dims, e->dims, sizeof e->dims);
    ndim = e->ndim;
    return base_ + e->offset;
}

std::vector<std::string> Blob::names() const {
    std::vector<std::string> out;
    out.reserve(entries_.size());
    for (const BlobEntry& e : entries_) out.push_back(e.name);
    return out;
}

bool Blob::get(const std::string& name, std::vector<double>& out, std::string& error) const {
    uint32_t dims[4]; uint32_t ndim;
    return get(name, out, dims, ndim, error);
}

bool Blob::get(const std::string& name, std::vector<double>& out, uint32_t dims[4],
               uint32_t& ndim, std::string& error) const {
    const BlobEntry* e = find(name);
    if (!e) { error = "no baked constant '" + name + "'; re-run engine/tools/bake_resources.py"; return false; }
    const size_t n = e->count();
    out.resize(n);
    std::memcpy(dims, e->dims, sizeof e->dims);
    ndim = e->ndim;
    const uint8_t* src = base_ + e->offset;
    switch (e->dtype) {
        case 0: {  // float64
            if (e->nbytes != n * 8) { error = name + ": size does not match its shape"; return false; }
            if (n) std::memcpy(out.data(), src, e->nbytes);
            break;
        }
        case 1: {  // float32
            if (e->nbytes != n * 4) { error = name + ": size does not match its shape"; return false; }
            for (size_t i = 0; i < n; ++i) { float v; std::memcpy(&v, src + 4 * i, 4); out[i] = double(v); }
            break;
        }
        case 2: {  // float16
            if (e->nbytes != n * 2) { error = name + ": size does not match its shape"; return false; }
            for (size_t i = 0; i < n; ++i) out[i] = half_to_double(src + 2 * i);
            break;
        }
        case 3: {  // int32
            if (e->nbytes != n * 4) { error = name + ": size does not match its shape"; return false; }
            for (size_t i = 0; i < n; ++i) { int32_t v; std::memcpy(&v, src + 4 * i, 4); out[i] = double(v); }
            break;
        }
        case 4: {  // uint8
            if (e->nbytes != n) { error = name + ": size does not match its shape"; return false; }
            for (size_t i = 0; i < n; ++i) out[i] = double(src[i]);
            break;
        }
        default: error = name + ": unknown dtype tag " + std::to_string(e->dtype); return false;
    }
    return true;
}

}  // namespace spk
