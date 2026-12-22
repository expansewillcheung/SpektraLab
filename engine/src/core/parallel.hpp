// parallel.hpp -- the one way the setup maths spreads over threads.
//
// Setup only: what a pixel costs is on the GPU. `row(i)` must write nothing
// another row reads or writes, so which thread takes which row cannot change a
// bit of the answer. At most four workers, all joined before returning; rows
// are handed out one at a time, because a Mac's cores are not all the same
// speed. A host that refuses a thread gets the rows computed by the ones it has.
#pragma once
#include <algorithm>
#include <atomic>
#include <cstddef>
#include <system_error>
#include <thread>
#include <vector>

namespace spk {

template <class Row>
void parallel_rows(size_t n, const Row& row) {
    std::atomic<size_t> next{0};
    const auto work = [&] {
        for (size_t i = next.fetch_add(1); i < n; i = next.fetch_add(1)) row(i);
    };
    std::vector<std::jthread> workers;   // joins at the end of the scope
    const size_t wanted = std::min<size_t>({n, 4, std::max(1u, std::thread::hardware_concurrency())});
    workers.reserve(wanted);
    try {
        for (size_t t = 1; t < wanted; ++t) workers.emplace_back(work);
    } catch (const std::system_error&) {
    }
    work();
}

}  // namespace spk
