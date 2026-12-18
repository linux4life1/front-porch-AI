// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
#pragma once

#include <cerrno>
#include <cstdlib>
#include <thread>
#ifdef _WIN32
#include <windows.h>
#else
#include <unistd.h>
#endif

inline void watch_parent() {
    // The parent holds the write end for the whole job. A crash closes
    // the pipe on all three platforms, even in a non-interruptible model call.
    // Use an unbuffered descriptor so the reader never holds a stdio lock
    // needed by normal process teardown.
    std::thread([] {
        char byte;
#ifdef _WIN32
        DWORD count = 0;
        ReadFile(GetStdHandle(STD_INPUT_HANDLE), &byte, 1, &count, nullptr);
#else
        while (::read(STDIN_FILENO, &byte, 1) < 0 && errno == EINTR) {}
#endif
        std::_Exit(3);
    }).detach();
}
