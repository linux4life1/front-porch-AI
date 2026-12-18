// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
#include "../voice_threads.h"
#include "parent_watch.h"
#include <chrono>
#include <cstdio>

static_assert(fpai::voice_thread_budget(0) == 1);
static_assert(fpai::voice_thread_budget(1) == 1);
static_assert(fpai::voice_thread_budget(2) == 1);
static_assert(fpai::voice_thread_budget(8) == 6);
static_assert(fpai::voice_thread_budget(32) == 12);

int main() {
    watch_parent();
    std::printf("ready %d\n", fpai::voice_threads());
    std::fflush(stdout);
    std::this_thread::sleep_for(std::chrono::seconds(15));
    return 1;
}
