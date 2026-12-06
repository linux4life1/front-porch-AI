// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
#include "zonos_native.h"

#include <algorithm>
#include <bit>
#include <cmath>
#include <condition_variable>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <mutex>
#include <stdexcept>
#include <thread>
#include <vector>

using namespace fpai::zonos;

namespace {

// The callback blocks when a reader stops draining the single bounded
// chunk. Cancellation wakes both the producer and the device.
struct Job {
    Cancel cancel;
    std::mutex mutex;
    std::condition_variable space;
    std::vector<int16_t> pcm;
    std::string error;
    size_t offset = 0;
    bool done = false;
    std::thread worker;
};

struct Runtime {
    std::filesystem::path pack;
    std::unique_ptr<Engine> engine;
    std::unique_ptr<AccentBundle> bundle;
};

Embedding read_voice(const std::filesystem::path &path) {
    std::ifstream file(path, std::ios::binary);
    std::array<unsigned char, 10> prefix{};
    const unsigned char magic[] = {0x93, 'N', 'U', 'M', 'P', 'Y', 1, 0};
    if (!file.read(reinterpret_cast<char *>(prefix.data()), prefix.size()) ||
        !std::equal(std::begin(magic), std::end(magic), prefix.begin())) {
        throw std::runtime_error("Invalid ZONOS3 voice file");
    }
    const size_t header_size = prefix[8] + (static_cast<size_t>(prefix[9]) << 8);
    if (header_size == 0 || header_size > 512) throw std::runtime_error("Invalid ZONOS3 voice header");
    std::string header(header_size, '\0');
    if (!file.read(header.data(), header.size()) || header.find("'<f4'") == std::string::npos ||
        header.find("(192,)") == std::string::npos || header.find("False") == std::string::npos) {
        throw std::runtime_error("Invalid ZONOS3 voice shape");
    }
    Embedding result{};
    static_assert(std::endian::native == std::endian::little);
    if (!file.read(reinterpret_cast<char *>(result.data()), sizeof(result)) || file.peek() != EOF ||
        !std::all_of(result.begin(), result.end(), [](float value) { return std::isfinite(value); })) {
        throw std::runtime_error("Invalid ZONOS3 embedding");
    }
    return result;
}

void queue_audio(Job &job, std::span<const float> samples) {
    while (!samples.empty()) {
        std::unique_lock lock(job.mutex);
        job.space.wait(lock, [&] { return job.offset == job.pcm.size() || job.cancel.requested(); });
        if (job.cancel.requested()) return;
        const size_t count = std::min<size_t>(samples.size(), 4096);
        job.pcm.resize(count);
        job.offset = 0;
        for (size_t i = 0; i != count; ++i) {
            const auto value = samples[i];
            if (!std::isfinite(value)) throw std::runtime_error("ZONOS3 returned a non-finite sample");
            job.pcm[i] = static_cast<int16_t>(std::lround(std::clamp(value, -1.f, 1.f) * 32767.f));
        }
        samples = samples.subspan(count);
    }
}

void run(Runtime &runtime, Job &job, const std::string &text, const std::string &voice,
         const std::string &accent, float dose, int output_rate, bool play) noexcept {
    try {
        if (job.cancel.requested()) {
            std::lock_guard lock(job.mutex);
            job.done = true;
            return;
        }
        if (dose != 0 && !runtime.bundle) {
            runtime.bundle = std::make_unique<AccentBundle>((runtime.pack / "steer.gguf").c_str());
        }
        if (!runtime.engine) {
            runtime.engine = std::make_unique<Engine>((runtime.pack / "backbone-ptq.gguf").c_str(), 4);
        }
        const auto base = read_voice(runtime.pack / (voice + ".embedding.npy"));
        const auto steered = dose == 0 ? base : runtime.bundle->apply(base, accent, dose);
        if (!job.cancel.requested()) {
            if (play) {
                Playback output(job.cancel, output_rate);
                if (runtime.engine->render(text.c_str(), steered, 42, true, job.cancel,
                        [&](auto chunk) { output.write(chunk); })) {
                    output.drain();
                }
            } else {
                runtime.engine->render(text.c_str(), steered, 42, true, job.cancel,
                    [&](auto chunk) { queue_audio(job, chunk); });
            }
        }
    } catch (const std::exception &error) {
        std::lock_guard lock(job.mutex);
        if (!job.cancel.requested()) job.error = error.what();
    } catch (...) {
        std::lock_guard lock(job.mutex);
        if (!job.cancel.requested()) job.error = "Unknown ZONOS3 error";
    }
    std::lock_guard lock(job.mutex);
    job.done = true;
}

}  // namespace

#define API extern "C" __attribute__((visibility("default")))

API int fpai_zonos3_abi() { return 1; }

API int fpai_zonos3_cpu_supported() {
#if defined(__x86_64__)
    return __builtin_cpu_supports("avx2") && __builtin_cpu_supports("fma") &&
           __builtin_cpu_supports("f16c") && __builtin_cpu_supports("bmi2");
#else
    return 0;
#endif
}

API Runtime *fpai_zonos3_open(const char *pack) noexcept {
    try {
        return pack ? new Runtime{std::filesystem::path(pack), nullptr, nullptr} : nullptr;
    } catch (...) {
        return nullptr;
    }
}

API void fpai_zonos3_close(Runtime *runtime) noexcept { delete runtime; }

// The caller serializes jobs per runtime, and closes each finished job before
// releasing the runtime. All input strings are copied before start returns.
API Job *fpai_zonos3_start(Runtime *runtime, const char *text, const char *voice,
                          const char *accent, float dose, int output_rate, int play) noexcept {
    if (!runtime || !text || !voice || !accent || !std::isfinite(dose) || output_rate < 22050 || output_rate > 88200) return nullptr;
    try {
        std::string voice_id(voice);
        if (voice_id != "savannah" && voice_id != "wyatt") return nullptr;
        auto job = std::make_unique<Job>();
        job->worker = std::thread(run, std::ref(*runtime), std::ref(*job), std::string(text),
                                  voice_id, std::string(accent), dose, output_rate, play != 0);
        return job.release();
    } catch (...) {
        return nullptr;
    }
}

API void fpai_zonos3_cancel(Job *job) noexcept {
    // Synchronize with the producer's predicate and transition to waiting.
    {
        std::lock_guard lock(job->mutex);
        job->cancel.request();
    }
    job->space.notify_all();
}

// Positive: sample count. Zero: completed. -1: error. -2: pending.
API int fpai_zonos3_read(Job *job, int16_t *buffer, int capacity) noexcept {
    std::lock_guard lock(job->mutex);
    if (!job->cancel.requested() && capacity > 0 && job->offset < job->pcm.size()) {
        size_t count = std::min(job->pcm.size() - job->offset, static_cast<size_t>(capacity));
        std::memcpy(buffer, job->pcm.data() + job->offset, count * sizeof(int16_t));
        job->offset += count;
        job->space.notify_one();
        return static_cast<int>(count);
    }
    if (!job->done) return -2;
    return job->error.empty() ? 0 : -1;
}

API const char *fpai_zonos3_error(Job *job) noexcept {
    // Read only after fpai_zonos3_read reports a terminal error.
    return job->error.c_str();
}

API void fpai_zonos3_job_free(Job *job) noexcept {
    fpai_zonos3_cancel(job);
    job->worker.join();
    delete job;
}
