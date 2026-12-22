// A damaged resource blob is refused at `open`, never read past its end.
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <string>
#include <vector>

#include "blob.hpp"

namespace {

struct Entry { uint32_t dtype, ndim, dims[4]; uint64_t offset, nbytes; };

std::string blob_with(const Entry& e) {
    std::string out("SPKR");
    const auto put = [&](const void* p, size_t n) { out.append(static_cast<const char*>(p), n); };
    const uint32_t head[3] = {1, 1, 0};
    put(head, 12);
    char name[64] = "x";
    put(name, 64);
    put(&e.dtype, 4); put(&e.ndim, 4); put(e.dims, 16); put(&e.offset, 8); put(&e.nbytes, 8);
    const uint16_t half[6] = {0x3C00, 0xC000, 0x0001, 0x8000, 0x7BFF, 0x3555};
    put(half, sizeof half);
    return out;
}

}  // namespace

int main(int argc, char** argv) {
    if (argc != 2) { std::fprintf(stderr, "usage: blob_checks <scratch file>\n"); return 2; }
    int failures = 0;
    const auto check = [&](const char* what, const Entry& e, bool want) {
        { std::ofstream f(argv[1], std::ios::binary); const std::string b = blob_with(e); f.write(b.data(), std::streamsize(b.size())); }
        std::string error;
        spk::Blob blob;
        const bool ok = blob.open(argv[1], error);
        std::printf("%s %s\n", ok == want ? "ok" : "FAIL", what);
        failures += ok != want;
        if (!ok || !want) return;
        std::vector<double> v;
        uint32_t dims[4], ndim;
        const double expect[6] = {1.0, -2.0, 0x1p-24, 0.0, 65504.0, 0.333251953125};
        const uint8_t* half = blob.half_view("x", dims, ndim);
        bool same = blob.get("x", v, error) && v.size() == 6 && half && ndim == 2 && dims[1] == 3;
        for (size_t i = 0; same && i < 6; ++i) same = v[i] == expect[i] && spk::half_to_double(half + 2 * i) == expect[i];
        std::printf("%s float16 values\n", same ? "ok" : "FAIL");
        failures += !same;
    };
    check("a good entry", {2, 2, {2, 3, 0, 0}, 120, 12}, true);
    check("more dimensions than an entry holds", {2, 5, {1, 1, 1, 1}, 120, 12}, false);
    check("an offset that wraps", {2, 2, {2, 3, 0, 0}, ~uint64_t(0) - 7, 12}, false);
    check("a payload past the end", {2, 2, {2, 3, 0, 0}, 120, 14}, false);
    check("a shape larger than the file", {2, 4, {1u << 31, 1u << 31, 2, 3}, 120, 12}, false);
    std::filesystem::remove(argv[1]);
    return failures ? 1 : 0;
}
