// Prints numbers so that two programs can be compared byte for byte. The Rust half is probe.rs.
#pragma once
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>
// A NaN is a NaN: its sign and payload carry nothing.
inline void put(const std::string& label, double v) {
    uint64_t b; std::memcpy(&b, &v, 8);
    if (v != v) std::printf("%s nan\n", label.c_str()); else std::printf("%s %016llx %.17g\n", label.c_str(), (unsigned long long)b, v);
}
inline void put(const std::string& label, float v) {
    uint32_t b; std::memcpy(&b, &v, 4);
    if (v != v) std::printf("%s nan\n", label.c_str()); else std::printf("%s %08x %.9g\n", label.c_str(), b, double(v));
}
inline void put(const std::string& label, const std::string& s) { std::printf("%s %s\n", label.c_str(), s.c_str()); }
inline void put(const std::string& label, const char* s) { put(label, std::string(s)); }
inline void put(const std::string& label, bool v) { put(label, std::string(v ? "true" : "false")); }
inline void put(const std::string& label, int v) { put(label, std::to_string(v)); }
inline void put(const std::string& label, size_t v) { put(label, std::to_string(v)); }
inline void put(const std::string& label, uint32_t v) { put(label, std::to_string(v)); }
template <class T> void put(const std::string& label, const T* v, size_t n) {
    for (size_t i = 0; i < n; ++i) put(label + "[" + std::to_string(i) + "]", v[i]);
}
template <class T> void put(const std::string& label, const std::vector<T>& v) { put(label, v.data(), v.size()); }
