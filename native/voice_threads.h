// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
#pragma once

#include <algorithm>
#include <bit>
#include <thread>
#if defined(_WIN32)
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#elif defined(__linux__)
#include <sched.h>
#endif

namespace fpai {
constexpr int voice_thread_budget(int available) {
    // Reserve at least one logical CPU on multicore hosts. Avoid saturating
    // memory bandwidth on large machines with concurrent rendering and UI work.
    return std::clamp(available - (available + 3) / 4, 1, 12);
}

inline int voice_threads() {
    int available = static_cast<int>(std::thread::hardware_concurrency());
#if defined(_WIN32)
    DWORD_PTR process_mask, system_mask;
    if (GetProcessAffinityMask(GetCurrentProcess(), &process_mask, &system_mask))
        available = std::popcount(process_mask);
#elif defined(__linux__)
    cpu_set_t mask;
    if (sched_getaffinity(0, sizeof(mask), &mask) == 0) available = CPU_COUNT(&mask);
#endif
    return voice_thread_budget(available);
}
}  // namespace fpai
