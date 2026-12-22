// blob.hpp -- the baked constants, mapped and looked up by name.
//
// `engine/tools/bake_resources.py` writes it; this reads it. Every entry is
// returned as float64 whatever it was stored as, because the reference
// arithmetic these feed is float64 and narrowing at the door would be a
// silent precision change nothing tests for. (`hanatos/spectra_lut` is stored
// float16 for size; the reference widens it to double too.)
//
// A missing key is an error with the key in the message, never a zero array:
// RFC-012 §4.1's named failure mode is a silently-wrong constant, and half of
// avoiding it is refusing to invent one.
#pragma once
#include <bit>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <string>
#include <vector>

namespace spk {

struct BlobEntry {
    std::string name;
    uint32_t dtype = 0;
    uint32_t ndim = 0;
    uint32_t dims[4] = {0, 0, 0, 0};
    uint64_t offset = 0;
    uint64_t nbytes = 0;

    size_t count() const {
        size_t n = 1;
        for (uint32_t i = 0; i < ndim; ++i) n *= dims[i];
        return ndim ? n : 0;
    }
};

// float16 -> double, exactly, subnormals and specials included. `p` need not be aligned.
inline double half_to_double(const uint8_t* p) {
    uint16_t h;
    std::memcpy(&h, p, 2);
    const uint64_t sign = uint64_t(h >> 15) << 63;
    const uint64_t exp = uint64_t(h >> 10) & 0x1Fu, man = uint64_t(h) & 0x3FFu;
    if (exp - 1 < 30) return std::bit_cast<double>(sign | (exp + 1008) << 52 | man << 42);
    if (exp == 0) return std::bit_cast<double>(sign | std::bit_cast<uint64_t>(double(man) * 0x1p-24));
    return std::bit_cast<double>(sign | (man ? 0x7FF8000000000000ull : 0x7FF0000000000000ull));
}

class Blob {
public:
    ~Blob();
    bool open(const std::string& path, std::string& error);
    bool has(const std::string& name) const;

    // Widened to double, copied out. These are all small (the largest is the
    // 5.97 MB spectra LUT) and read once at setup, so a copy costs nothing
    // and buys the caller an owned, aligned, contiguous array.
    bool get(const std::string& name, std::vector<double>& out, std::string& error) const;
    bool get(const std::string& name, std::vector<double>& out, uint32_t dims[4],
             uint32_t& ndim, std::string& error) const;

    // A float16 table where it lies in the mapped file, for a caller that reads
    // each value once: widened, the spectra LUT is 24 MB of fresh pages. Null
    // when the entry is missing, is not float16, or does not match its shape.
    // Valid for as long as this Blob.
    const uint8_t* half_view(const std::string& name, uint32_t dims[4], uint32_t& ndim) const;

    std::vector<std::string> names() const;

private:
    const BlobEntry* find(const std::string& name) const;

    const uint8_t* base_ = nullptr;
    size_t size_ = 0;
#ifdef _WIN32
    void* file_handle_ = nullptr;
    void* mapping_handle_ = nullptr;
#else
    int fd_ = -1;
#endif
    std::vector<BlobEntry> entries_;
};

}  // namespace spk
