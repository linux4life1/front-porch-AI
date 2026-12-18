// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
#include "../voice_threads.h"
#include "audiocpp.h"
#include "parent_watch.h"

#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <memory>
#include <stdexcept>
#include <string>
#include <string_view>
#include <vector>

#ifdef _WIN32
#include <fcntl.h>
#include <io.h>
#include <windows.h>
#elif defined(__APPLE__)
#include <mach/mach.h>
#endif

namespace {
constexpr uint32_t protocol = 0x31435646;  // FVC1, little endian.
constexpr int sample_rate = 24000;
constexpr size_t max_frames = sample_rate * 30;
constexpr size_t max_description = 1024;
constexpr auto transcript = "I'll leave the blue lantern by the window, and we can talk when the station is quiet.";

template <typename T, void (*Free)(T *)>
using Handle = std::unique_ptr<T, decltype(Free)>;

void check(audiocpp_status status) {
    if (status == AUDIOCPP_OK) return;
    const char *error = audiocpp_last_error();
    throw std::runtime_error(error && *error ? error : "Voice generation failed");
}

void log(audiocpp_log_level level, const char *message, void *) {
    if (level >= AUDIOCPP_LOG_LEVEL_ERROR && message) std::fputs(message, stderr);
}

uint32_t read_u32() {
    std::array<unsigned char, 4> bytes{};
    if (std::fread(bytes.data(), 1, bytes.size(), stdin) != bytes.size()) {
        throw std::runtime_error("Incomplete voice creation request");
    }
    return uint32_t(bytes[0]) | (uint32_t(bytes[1]) << 8) |
           (uint32_t(bytes[2]) << 16) | (uint32_t(bytes[3]) << 24);
}

void append(std::vector<unsigned char> &bytes, uint32_t number, size_t width = 4) {
    for (size_t i = 0; i < width; ++i) bytes.push_back((number >> (8 * i)) & 255);
}

void append(std::vector<unsigned char> &bytes, std::string_view value) {
    bytes.insert(bytes.end(), value.begin(), value.end());
}

std::vector<unsigned char> encode_wave(const float *samples, size_t frames, int rate, int channels) {
    if (!samples || rate != sample_rate || channels != 1 || frames < sample_rate || frames > max_frames) {
        throw std::runtime_error("Expected 1 to 30 seconds of mono 24 kHz audio");
    }
    std::vector<unsigned char> wave;
    wave.reserve(44 + frames * 2);
    append(wave, "RIFF");
    append(wave, uint32_t(36 + frames * 2));
    append(wave, "WAVEfmt ");
    append(wave, 16);
    append(wave, 1, 2);
    append(wave, 1, 2);
    append(wave, sample_rate);
    append(wave, sample_rate * 2);
    append(wave, 2, 2);
    append(wave, 16, 2);
    append(wave, "data");
    append(wave, uint32_t(frames * 2));
    size_t clipped = 0;
    size_t consecutive = 0;
    float peak = 0;
    for (size_t index = 0; index < frames; ++index) {
        const float value = samples[index];
        const float magnitude = std::abs(value);
        if (!std::isfinite(value) || magnitude > 1) throw std::runtime_error("Invalid audio samples");
        if (magnitude > 0.999f) {
            ++clipped;
            if (++consecutive >= 3) throw std::runtime_error("The generated audio is clipped");
        } else {
            consecutive = 0;
        }
        if (magnitude > peak) peak = magnitude;
        append(wave, static_cast<uint16_t>(std::lround(value * 32767)), 2);
    }
    if (clipped > frames / 1000) throw std::runtime_error("The generated audio is clipped");
    if (peak * 32767 < 256) throw std::runtime_error("The generated audio is too quiet");
    return wave;
}

uint64_t available_memory() {
#ifdef _WIN32
    MEMORYSTATUSEX state{};
    state.dwLength = sizeof(state);
    if (GlobalMemoryStatusEx(&state)) return state.ullAvailPhys;
#elif defined(__APPLE__)
    const auto host = mach_host_self();
    vm_statistics64_data_t state{};
    mach_msg_type_number_t length = HOST_VM_INFO64_COUNT;
    vm_size_t page = 0;
    const bool read = host_page_size(host, &page) == KERN_SUCCESS &&
                      host_statistics64(host, HOST_VM_INFO64, reinterpret_cast<host_info64_t>(&state), &length) == KERN_SUCCESS;
    mach_port_deallocate(mach_task_self(), host);
    if (read) return (uint64_t(state.free_count) + state.inactive_count) * page;
#elif defined(__linux__)
    std::ifstream meminfo("/proc/meminfo");
    std::string field;
    while (meminfo >> field) {
        uint64_t amount = 0;
        if (field == "MemAvailable:" && meminfo >> amount) return amount * 1024;
        meminfo.ignore(512, '\n');
    }
#endif
    throw std::runtime_error("Could not check available system memory");
}

void report_capacity(const std::filesystem::path &directory) {
    const auto memory = available_memory();
    const auto disk = std::filesystem::space(directory).available;
    std::printf("%llu %llu\n", static_cast<unsigned long long>(memory), static_cast<unsigned long long>(disk));
}
void generate(std::string_view provider, const char *model_path) {
    const bool moss = provider == "moss";
    if (!moss && provider != "qwen") throw std::runtime_error("Unknown voice creator provider");
    if (read_u32() != protocol) throw std::runtime_error("Voice creator request version mismatch");
    const auto seed_value = read_u32();
    if (seed_value > INT32_MAX) throw std::runtime_error("Invalid voice creation seed");
    const auto seed = std::to_string(seed_value);
    const auto length = read_u32();
    if (length < 1 || length > max_description) throw std::runtime_error("Invalid voice description size");
    std::string description(length, '\0');
    if (std::fread(description.data(), 1, length, stdin) != length ||
        description.find('\0') != std::string::npos) {
        throw std::runtime_error("Invalid voice description");
    }

    watch_parent();

    audiocpp_registry *raw_registry = nullptr;
    check(audiocpp_registry_create(nullptr, &raw_registry));
    const Handle<audiocpp_registry, audiocpp_registry_free> registry(raw_registry, audiocpp_registry_free);
    audiocpp_model *raw_model = nullptr;
    const audiocpp_model_config config{moss ? "moss_voicegen" : "qwen3_tts", nullptr, nullptr, nullptr};
    check(audiocpp_model_load(registry.get(), model_path, &config, nullptr, &raw_model));
    const Handle<audiocpp_model, audiocpp_model_free> model(raw_model, audiocpp_model_free);
    audiocpp_session *raw_session = nullptr;
    const audiocpp_backend_config backend{"cpu", 0, fpai::voice_threads()};
    check(audiocpp_session_create(model.get(), "vdes", "offline", &backend, nullptr, &raw_session));
    const Handle<audiocpp_session, audiocpp_session_free> session(raw_session, audiocpp_session_free);
    const Handle<audiocpp_request, audiocpp_request_free> request(audiocpp_request_create(), audiocpp_request_free);
    if (!request) throw std::runtime_error("Could not allocate voice creation request");
    auto set = [&](const char *key, const char *value) {
        check(audiocpp_request_set_option(request.get(), key, value));
    };
    check(audiocpp_request_set_text(request.get(), transcript, "English"));
    set("instruct", description.c_str());
    set("seed", seed.c_str());
    set("temperature", moss ? "1.3" : "0.9");
    set("top_k", "50");
    set("top_p", moss ? "0.6" : "1.0");
    set("repetition_penalty", moss ? "1.1" : "1.05");
    if (moss) {
        set("text_temperature", "1.5");
        // Give an unhurried take time to finish the calibration sentence.
        set("min_frames", "52");
        set("max_frames", "375");
    } else {
        set("max_tokens", "375");
    }

    audiocpp_result *raw_result = nullptr;
    check(audiocpp_session_run(session.get(), request.get(), &raw_result));
    const Handle<audiocpp_result, audiocpp_result_free> result(raw_result, audiocpp_result_free);
    const float *samples = nullptr;
    size_t frames = 0;
    int rate = 0, channels = 0;
    check(audiocpp_result_audio(result.get(), &samples, &frames, &rate, &channels));
    const auto wave = encode_wave(samples, frames, rate, channels);
    std::vector<unsigned char> header;
    append(header, protocol);
    append(header, static_cast<uint32_t>(wave.size()));
    if (std::fwrite(header.data(), 1, header.size(), stdout) != header.size() ||
        std::fwrite(wave.data(), 1, wave.size(), stdout) != wave.size() ||
        std::fflush(stdout) != 0) {
        throw std::runtime_error("Could not return generated audio");
    }
}
}  // namespace

#ifdef _WIN32
int wmain(int argc, wchar_t *argv[]) {
    if (argc == 2 && std::wstring_view(argv[1]) == L"--version") {
#else
int main(int argc, char *argv[]) {
    if (argc == 2 && std::string_view(argv[1]) == "--version") {
#endif
        std::puts("front-porch-voice-creator 2");
        return 0;
    }
    if (argc != 3) return 2;
    try {
#ifdef _WIN32
        if (std::wstring_view(argv[1]) == L"--capacity") {
#else
        if (std::string_view(argv[1]) == "--capacity") {
#endif
            report_capacity(argv[2]);
            return 0;
        }
        audiocpp_log_set(log, nullptr);
#ifdef _WIN32
        if (_setmode(_fileno(stdin), _O_BINARY) == -1 || _setmode(_fileno(stdout), _O_BINARY) == -1) {
            throw std::runtime_error("Could not configure binary audio transport");
        }
        const int length = WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, argv[2], -1, nullptr, 0, nullptr, nullptr);
        if (length <= 0) throw std::runtime_error("Invalid model path");
        std::string path(length, '\0');
        if (!WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, argv[2], -1, path.data(), length, nullptr, nullptr)) {
            throw std::runtime_error("Invalid model path");
        }
        const auto provider = std::wstring_view(argv[1]);
        generate(provider == L"moss" ? "moss" : provider == L"qwen" ? "qwen" : "", path.c_str());
#else
        generate(argv[1], argv[2]);
#endif
        return 0;
    } catch (const std::exception &error) {
        std::fprintf(stderr, "%s\n", error.what());
        return 1;
    }
}
