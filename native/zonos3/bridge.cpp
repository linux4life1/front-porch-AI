// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
#include "../voice_threads.h"
#include "zonos_native.h"

#if defined(__APPLE__)
#import <Foundation/NSProcessInfo.h>
#endif

#include <algorithm>
#include <bit>
#include <cmath>
#include <condition_variable>
#if defined(_MSC_VER) && defined(_M_X64)
#include <intrin.h>
#elif defined(__x86_64__)
#include <cpuid.h>
#endif
#include <cstring>
#include <filesystem>
#include <fstream>
#include <mutex>
#include <optional>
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
    std::optional<Embedding> embedding;
    std::string error;
    size_t offset = 0;
    bool done = false;
    std::thread worker;
};

std::string utf8_path(const std::filesystem::path &path) {
    const auto utf8 = path.u8string();
    return {utf8.begin(), utf8.end()};
}

struct Runtime {
    std::filesystem::path pack;
    std::unique_ptr<Engine> engine;
    std::unique_ptr<AccentBundle> bundle;

    Engine &load() {
        if (!engine) {
            const auto threads = fpai::voice_threads();
            engine = std::make_unique<Engine>(utf8_path(pack / "backbone-ptq.gguf").c_str(), threads);
        }
        return *engine;
    }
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

bool catalog_id(std::string_view voice) {
    if (voice.size() != 10 + 36 || !voice.starts_with("zonos-ref-")) return false;
    const auto uuid = voice.substr(10);
    for (size_t i = 0; i < uuid.size(); ++i) {
        const bool dash = i == 8 || i == 13 || i == 18 || i == 23;
        if (dash ? uuid[i] != '-' : std::string_view("0123456789abcdef").find(uuid[i]) == std::string_view::npos) return false;
    }
    return true;
}

Embedding voice_for(Runtime &runtime, const std::string &voice) {
    if (!catalog_id(voice)) return read_voice(runtime.pack / (voice + ".embedding.npy"));
    const auto entry = runtime.pack.parent_path() / "zonos3-voices-v1" / voice;
    if (std::filesystem::exists(entry / "metadata.pending.json")) {
        throw std::runtime_error("The selected ZONOS3 reference is not active");
    }
    std::ifstream file(entry / "embedding.bin", std::ios::binary);
    Embedding result{};
    if (!file.read(reinterpret_cast<char *>(result.data()), sizeof(result)) || file.peek() != EOF ||
        !std::all_of(result.begin(), result.end(), [](float sample) { return std::isfinite(sample); })) {
        throw std::runtime_error("The selected ZONOS3 reference is unavailable");
    }
    return result;
}

template <class Function>
void work(Job &job, Function operation) noexcept {
    const auto execute = [&] {
        try {
            if (!job.cancel.requested()) operation();
        } catch (const std::exception &error) {
            if (!job.cancel.requested()) job.error = error.what();
        } catch (...) {
            if (!job.cancel.requested()) job.error = "Unknown ZONOS3 error";
        }
    };
#if defined(__APPLE__)
    // A phone can be listening while every host window is hidden. App Nap
    // throttles the compute threads at their barriers. Keep only this job
    // active, including cancellation, without preventing idle system sleep.
    @autoreleasepool {
        // PCM is drained in small chunks on a timer. Delaying that timer
        // also blocks the producer when the queue fills.
        [[NSProcessInfo processInfo] performActivityWithOptions:(NSActivityUserInitiatedAllowingIdleSystemSleep | NSActivityLatencyCritical)
            reason:@"Generating local speech" usingBlock:^{ execute(); }];
    }
#else
    execute();
#endif
    std::lock_guard lock(job.mutex);
    job.done = true;
}

void run(Runtime &runtime, Job &job, const std::string &text, const std::string &voice,
         const std::string &accent, float dose, int output_rate, bool play,
         const std::optional<Embedding> &candidate, const std::string &direction, float strength) noexcept {
    work(job, [&] {
        if ((dose != 0 || strength != 0) && !runtime.bundle) {
            runtime.bundle = std::make_unique<AccentBundle>(utf8_path(runtime.pack / "steer.gguf").c_str());
        }
        // Strong whisper steering on Mini erodes consonants and can turn
        // short replies into hiss. Keep the full slider within 0..1.8.
        const bool whisper = direction == "delivery.whisper";
        if (whisper && strength > 0 && strength <= 3.f) strength *= .6f;
        const auto delta = strength == 0 ? std::optional<Delivery>{} : runtime.bundle->delivery(direction, strength);
        const auto base = candidate ? *candidate : voice_for(runtime, voice);
        const auto steered = dose == 0 ? base : runtime.bundle->apply(base, accent, dose);
        if (job.cancel.requested()) return;
        auto &engine = runtime.load();
        if (job.cancel.requested()) return;
        std::optional<Playback> output;
        if (play) output.emplace(job.cancel, output_rate);
        // Preserve the natural level change. Only taper an additional
        // ~2 dB at full intensity, shared by device, WAV and streaming.
        const float gain = delta && whisper ? std::exp2(-.2f * std::max(0.f, strength)) : 1.f;
        std::vector<float> quiet;
        const auto emit = [&](std::span<const float> chunk) {
            if (gain < 1.f) {
                quiet.resize(chunk.size());
                std::transform(chunk.begin(), chunk.end(), quiet.begin(), [&](float value) { return value * gain; });
                chunk = quiet;
            }
            if (output) output->write(chunk);
            else queue_audio(job, chunk);
        };
        if (engine.render(text.c_str(), steered, 42, true, job.cancel, emit, delta ? &*delta : nullptr) && output)
            output->drain();
    });
}

void prepare(Runtime &runtime, Job &job, const std::vector<float> &samples, int rate) noexcept {
    work(job, [&] {
        auto &engine = runtime.load();
        if (!job.cancel.requested()) job.embedding = engine.embed(samples, rate, job.cancel);
    });
}

}  // namespace

#if defined(_WIN32)
#define API extern "C" __declspec(dllexport)
#else
#define API extern "C" __attribute__((visibility("default")))
#endif

API int fpai_zonos3_abi() { return 2; }

API int fpai_zonos3_cpu_supported() {
#if defined(_MSC_VER) && defined(_M_X64)
    int registers[4]{};
    __cpuid(registers, 0);
    if (registers[0] < 7) return 0;
    __cpuid(registers, 1);
    constexpr int leaf1 = (1 << 27) | (1 << 28) | (1 << 29) | (1 << 12) | (1 << 20);
    if ((registers[2] & leaf1) != leaf1 || (_xgetbv(0) & 6u) != 6u) return 0;
    __cpuidex(registers, 7, 0);
    constexpr int leaf7 = (1 << 5) | (1 << 8);
    return (registers[1] & leaf7) == leaf7;
#elif defined(__x86_64__)
    unsigned eax = 0, ebx = 0, ecx = 0, edx = 0;
    constexpr unsigned leaf1 = bit_OSXSAVE | bit_AVX | bit_F16C | bit_FMA | bit_SSE4_2;
    if (!__get_cpuid(1, &eax, &ebx, &ecx, &edx) || (ecx & leaf1) != leaf1) return 0;
    // Only execute XGETBV after CPUID reports that the OS added XSAVE support.
    asm volatile("xgetbv" : "=a"(eax), "=d"(edx) : "c"(0));
    if ((eax & 6u) != 6u) return 0;
    constexpr unsigned leaf7 = bit_AVX2 | bit_BMI2;
    return __get_cpuid_count(7, 0, &eax, &ebx, &ecx, &edx) && (ebx & leaf7) == leaf7;
#elif defined(__aarch64__) || defined(_M_ARM64)
    return 1;
#else
    return 0;
#endif
}

API Runtime *fpai_zonos3_open(const char *pack) noexcept {
    try {
        return pack ? new Runtime{std::filesystem::path(reinterpret_cast<const char8_t *>(pack)), nullptr, nullptr} : nullptr;
    } catch (...) {
        return nullptr;
    }
}

API void fpai_zonos3_close(Runtime *runtime) noexcept { delete runtime; }

// The caller serializes jobs per runtime, and closes each finished job before
// releasing the runtime. All input strings are copied before start returns.
API Job *fpai_zonos3_directed(Runtime *runtime, const char *text, const char *voice, const float *samples,
                              const char *accent, float dose, int output_rate, int play,
                              const char *direction, float strength) noexcept {
    if (!runtime || !text || !voice || !accent || !direction || !std::isfinite(dose) ||
        !std::isfinite(strength) || output_rate < 22050 || output_rate > 88200) return nullptr;
    try {
        std::string voice_id(voice);
        std::optional<Embedding> candidate;
        if (samples) {
            auto &embedding = candidate.emplace();
            std::copy_n(samples, embedding.size(), embedding.begin());
            if (!std::all_of(embedding.begin(), embedding.end(), [](float v) { return std::isfinite(v); })) return nullptr;
        } else if (voice_id != "savannah" && voice_id != "wyatt" && !catalog_id(voice_id)) {
            return nullptr;
        }
        auto job = std::make_unique<Job>();
        job->worker = std::thread(run, std::ref(*runtime), std::ref(*job), std::string(text), voice_id,
                                  std::string(accent), dose, output_rate, play != 0, candidate, std::string(direction), strength);
        return job.release();
    } catch (...) {
        return nullptr;
    }
}

API Job *fpai_zonos3_start(Runtime *runtime, const char *text, const char *voice,
                          const char *accent, float dose, int output_rate, int play) noexcept {
    return fpai_zonos3_directed(runtime, text, voice, nullptr, accent, dose, output_rate, play, "", 0);
}

// A committed catalog entry can supply its embedding while the compatibility
// metadata filename still needs repair. Authorization stays in Dart.
API Job *fpai_zonos3_play_embedding(Runtime *runtime, const char *text, const float *samples,
                                   const char *accent, float dose, int output_rate, int play) noexcept {
    return fpai_zonos3_directed(runtime, text, "", samples, accent, dose, output_rate, play, "", 0);
}

// Audition a private authoring take without publishing it in the voice catalog.
API Job *fpai_zonos3_start_embedding(Runtime *runtime, const char *text, const float *samples,
                                    const char *accent, float dose) noexcept {
    return fpai_zonos3_play_embedding(runtime, text, samples, accent, dose, sample_rate, 0);
}

API Job *fpai_zonos3_prepare(Runtime *runtime, const float *samples, int frames, int rate) noexcept {
    if (!runtime || !samples || rate < 8000 || rate > 48000 || frames < rate || frames > rate * 30) return nullptr;
    try {
        auto job = std::make_unique<Job>();
        job->worker = std::thread(prepare, std::ref(*runtime), std::ref(*job), std::vector<float>(samples, samples + frames), rate);
        return job.release();
    } catch (...) {
        return nullptr;
    }
}

API int fpai_zonos3_embedding(Job *job, float *output) noexcept {
    std::lock_guard lock(job->mutex);
    if (!job->done || job->cancel.requested() || !job->embedding || !output) return 0;
    const auto &value = *job->embedding;
    if (!std::all_of(value.begin(), value.end(), [](float sample) { return std::isfinite(sample); })) return 0;
    std::memcpy(output, value.data(), sizeof(value));
    return 1;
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

// Standalone story output. The synthesis runtime can render ahead while
// this device plays buffered PCM from multiple speakers without reopening.
struct StoryOutput {
    Cancel cancel;
    Playback playback;
    explicit StoryOutput(int rate) : playback(cancel, rate) {}
};

API StoryOutput *fpai_zonos3_output_open(int rate) {
    try {
        return new StoryOutput(rate);
    } catch (...) {
        return nullptr;
    }
}

API int fpai_zonos3_output_write(StoryOutput *out, const int16_t *data, int count) {
    if (!out || !data || count < 0) return -1;
    return out->playback.enqueue({data, static_cast<size_t>(count)});
}

API int64_t fpai_zonos3_output_position(StoryOutput *out) { return out->playback.position(); }

API void fpai_zonos3_output_pause(StoryOutput *out, int paused) { out->playback.pause(paused != 0); }

API void fpai_zonos3_output_close(StoryOutput *out) { delete out; }
