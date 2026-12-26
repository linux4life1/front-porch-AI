// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Exercise the exported app ABI from a process that loads the packaged
// library. Use the curated model pack and audio generated during this run.
#include <algorithm>
#include <array>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <memory>
#include <stdexcept>
#include <string_view>
#include <thread>
#include <vector>

extern "C" {
int fpai_zonos3_abi();
int fpai_zonos3_cpu_supported();
void *fpai_zonos3_open(const char *);
void fpai_zonos3_close(void *);
void *fpai_zonos3_directed(void *, const char *, const char *, const float *, const char *, float, int, int, const char *, float);
void *fpai_zonos3_start(void *, const char *, const char *, const char *, float, int, int);
void *fpai_zonos3_play_embedding(void *, const char *, const float *, const char *, float, int, int);
void *fpai_zonos3_prepare(void *, const float *, int, int);
int fpai_zonos3_embedding(void *, float *);
void fpai_zonos3_cancel(void *);
int fpai_zonos3_read(void *, int16_t *, int);
const char *fpai_zonos3_error(void *);
void fpai_zonos3_job_free(void *);
}

namespace {
using namespace std::chrono_literals;
using Runtime = std::unique_ptr<void, decltype(&fpai_zonos3_close)>;
using Job = std::unique_ptr<void, decltype(&fpai_zonos3_job_free)>;
constexpr int sample_rate = 44100;
constexpr char script[] = "The ferry lights were still on when the rain began to fall across the quiet harbour.";
constexpr char reference_id[] = "zonos-ref-01234567-0123-0123-0123-0123456789ab";

void require(bool condition, const char *message) {
    if (!condition) throw std::runtime_error(message);
}

void collect(const Job &job, std::vector<int16_t> &audio, bool stop_after_pcm = false) {
    require(job != nullptr, "could not start the FFI job");
    const auto until = std::chrono::steady_clock::now() + 2min;
    std::array<int16_t, 4096> chunk{};
    while (std::chrono::steady_clock::now() < until) {
        const auto count = fpai_zonos3_read(job.get(), chunk.data(), static_cast<int>(chunk.size()));
        if (count == 0) return;
        if (count == -1) throw std::runtime_error(fpai_zonos3_error(job.get()));
        if (count == -2) {
            std::this_thread::sleep_for(2ms);
        } else {
            require(count > 0 && count <= chunk.size(), "invalid PCM chunk");
            audio.insert(audio.end(), chunk.begin(), chunk.begin() + count);
            if (stop_after_pcm) fpai_zonos3_cancel(job.get());
        }
    }
    throw std::runtime_error("ZONOS3 smoke job timed out after " + std::to_string(audio.size()) + " PCM samples");
}

std::vector<int16_t> render(const Runtime &runtime, const char *voice,
                            const char *accent = "", float strength = 0.f,
                            bool stop_after_pcm = false, bool device = false) {
    const Job job(fpai_zonos3_start(runtime.get(), script, voice, accent, strength, sample_rate, device),
                  fpai_zonos3_job_free);
    std::vector<int16_t> audio;
    collect(job, audio, stop_after_pcm);
    return audio;
}
}  // namespace

int main(int argc, char **argv) try {
    require(fpai_zonos3_abi() == 2, "incompatible bridge ABI");
    const bool capable = fpai_zonos3_cpu_supported() != 0;
    if (argc == 2 && std::string_view(argv[1]) == "--expect-unsupported") {
        require(!capable, "CPU gate accepted a profile below the x64 ISA floor");
        return 0;
    }
    require(capable, "host CPU does not meet the runtime requirements");
    require(argc == 2 || argc == 3, "usage: zonos3-smoke MODEL_PACK [--device]");
    const bool playback = argc == 3 && std::string_view(argv[2]) == "--device";
    require(argc == 2 || playback, "unknown smoke argument");

    const Runtime runtime(fpai_zonos3_open(argv[1]), fpai_zonos3_close);
    require(runtime != nullptr, "model path could not be opened");
    std::cout << "Rendering neutral speech on " << std::thread::hardware_concurrency() << " hardware threads" << std::endl;
    const auto neutral = render(runtime, "savannah");
    require(neutral.size() >= sample_rate &&
            std::any_of(neutral.begin(), neutral.end(), [](int16_t sample) { return std::abs(sample) > 512; }),
            "neutral voice did not render audible PCM");

    std::cout << "Rendering Irish and Australian speech" << std::endl;
    const auto irish = render(runtime, "savannah", "accents_en.irish", 2.f);
    const auto spanish = render(runtime, "savannah", "accents_l1.spa", 0.5f);
    require(!spanish.empty() && spanish != neutral && spanish != irish, "L1 accent did not produce distinct PCM");
    const auto australian = render(runtime, "savannah", "accents_en.australian", 2.f);
    require(!irish.empty() && !australian.empty() && irish != australian &&
            irish != neutral && australian != neutral, "regional accents did not produce distinct PCM");

    std::cout << "Checking cancellation and recovery" << std::endl;
    const auto stopped = render(runtime, "savannah", "", 0.f, true);
    require(!stopped.empty() && stopped.size() <= 4096, "PCM continued after cancellation");
    require(render(runtime, "savannah") == neutral, "next voice did not recover the neutral reference");

    std::cout << "Preparing a reference voice from generated PCM" << std::endl;
    std::vector<float> reference;
    reference.reserve(neutral.size());
    for (auto sample : neutral) reference.push_back(sample / 32768.f);
    const Job preparation(fpai_zonos3_prepare(runtime.get(), reference.data(), static_cast<int>(reference.size()), sample_rate),
                          fpai_zonos3_job_free);
    std::vector<int16_t> unexpected_pcm;
    collect(preparation, unexpected_pcm);
    std::array<float, 192> embedding{};
    require(unexpected_pcm.empty() && fpai_zonos3_embedding(preparation.get(), embedding.data()) == 1,
            "reference audio did not produce a speaker embedding");

    const auto catalog = std::filesystem::path(reinterpret_cast<const char8_t *>(argv[1])).parent_path() / "zonos3-voices-v1" / reference_id;
    std::filesystem::create_directories(catalog);
    std::ofstream output(catalog / "embedding.bin", std::ios::binary);
    output.write(reinterpret_cast<const char *>(embedding.data()), sizeof(embedding));
    output.close();
    require(output.good() && !render(runtime, reference_id).empty(), "imported reference could not render from the catalog");
    const auto marker = catalog / "metadata.pending.json";
    std::ofstream(marker).close();
    bool rejected = false;
    try {
        render(runtime, reference_id);
    } catch (const std::runtime_error &error) {
        rejected = std::string_view(error.what()) == "The selected ZONOS3 reference is not active";
    }
    require(rejected, "a raw catalog lookup played a pending reference");
    const Job committed(fpai_zonos3_play_embedding(runtime.get(), script, embedding.data(), "", 0.f, sample_rate, 0), fpai_zonos3_job_free);
    std::vector<int16_t> committed_pcm;
    collect(committed, committed_pcm);
    require(committed_pcm.size() >= sample_rate &&
            std::any_of(committed_pcm.begin(), committed_pcm.end(), [](int16_t sample) { return std::abs(sample) > 512; }),
            "the explicitly prepared embedding did not produce audible speech");
    std::filesystem::remove(marker);
    const auto directed = [&](const char *id, const float *speaker, float strength, const char *control = "delivery.tempo") {
        const Job job(fpai_zonos3_directed(runtime.get(), script, id, speaker, "accents_en.irish", 0.5f,
                                           sample_rate, 0, control, strength), fpai_zonos3_job_free);
        std::vector<int16_t> audio;
        collect(job, audio);
        require(audio.size() >= sample_rate, "empty directed speech");
        return audio;
    };
    const auto original = directed(reference_id, nullptr, 0);
    require(directed(reference_id, embedding.data(), 1.0f, "delivery.unknown") == original,
            "unavailable control must preserve the neutral speaker");
    const auto slow = directed(reference_id, embedding.data(), -1.5f);
    const auto fast = directed(reference_id, nullptr, 1.5f);
    require(original != slow && original != fast && slow != fast, "delivery has no effect on saved voices");
    require(directed(reference_id, embedding.data(), 0) == original, "delivery leaked into neutral speech");
    require(directed("savannah", nullptr, 0) != directed("savannah", nullptr, 1.5f), "preset delivery has no effect");
    std::cout << "Saved voice frames: neutral=" << original.size() << " slow=" << slow.size()
              << " fast=" << fast.size() << " reset and preset checks passed" << std::endl;
    if (playback) render(runtime, reference_id, "accents_en.irish", 2.f, false, true);
    std::cout << "ZONOS3 ABI 2: neutral=" << neutral.size() << " Irish=" << irish.size()
              << " Australian=" << australian.size() << " PCM samples, cancel/recovery and reference playback passed"
              << (playback ? ", device playback completed" : "") << '\n';
    return 0;
} catch (const std::exception &error) {
    std::cerr << error.what() << '\n';
    return 1;
}
