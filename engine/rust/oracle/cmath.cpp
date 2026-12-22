// The maths library itself, over a spread of arguments: core/cm.rs must call what C++ calls.
#include "probe.hpp"
#include <cmath>
int main() {
    for (int i = 0; i < 4000; ++i) {
        const double x = std::ldexp(1.0 + i / 4096.0, i % 21 - 12), y = (i % 97) / 13.0 - 3.0;
        const float xf = float(x), yf = float(y);
#define P(f) put(#f, std::f(x)); put(#f "f", std::f(xf));
        P(exp2) P(expm1) P(log) P(log2) P(log10) P(log1p) P(sin) P(cos) P(tan) put("cbrt", std::cbrt(x)); P(sqrt)
        put("exp", std::exp(y)); put("expf", std::exp(yf));
        put("asin", std::asin(y / 4.5)); put("acos", std::acos(y / 4.5));
        put("pow", std::pow(x, y)); put("powf", std::pow(xf, yf)); put("pow10", std::pow(10.0, y)); put("pow2", std::pow(2.0, y)); put("sq", std::pow(y, 2.0));
        put("atan2", std::atan2(y, x)); put("hypot", std::hypot(x, y)); put("erf", std::erf(y)); put("erfc", std::erfc(y));
        put("fused", x * y + 0.1); put("fused2", x * y + y * 0.3); put("fused3", 0.7 - x * y); put("fusedf", xf * yf + 0.1f);
    }
}
