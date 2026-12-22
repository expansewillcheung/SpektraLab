//! Rows of a table over at most four threads (parallel.hpp). The one `unsafe` splits the output.
use std::sync::atomic::{AtomicUsize, Ordering};

/// Calls `f(i, row)` once for every `row_len` chunk of `out`.
pub fn parallel_rows<T: Send, F: Fn(usize, &mut [T]) + Sync>(out: &mut [T], row_len: usize, f: F) {
    if row_len == 0 || out.is_empty() { return; }
    struct Rows<T>(*mut T);
    // SAFETY: each row is handed to exactly one thread (the counter), and `T: Send`.
    unsafe impl<T: Send> Sync for Rows<T> {}
    let n = out.len() / row_len;
    let (next, rows) = (AtomicUsize::new(0), Rows(out.as_mut_ptr()));
    let work = || {
        let rows = &rows;
        loop {
            let i = next.fetch_add(1, Ordering::Relaxed);
            if i >= n { break; }
            // SAFETY: `i < n` is handed out once, so rows never alias, and row `i` is inside `out`.
            f(i, unsafe { std::slice::from_raw_parts_mut(rows.0.add(i * row_len), row_len) });
        }
    };
    let wanted = std::thread::available_parallelism().map_or(1, |c| c.get()).min(4).min(n);
    std::thread::scope(|s| {
        for _ in 1..wanted {
            if std::thread::Builder::new().spawn_scoped(s, work).is_err() { break; }
        }
        work();
    });
}
