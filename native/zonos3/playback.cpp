// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
#include "zonos_native.h"
#include "miniaudio.h"

#include <algorithm>
#include <chrono>
#include <cstring>
#include <stdexcept>
#include <thread>

namespace fpai::zonos {
namespace {

using namespace std::chrono_literals;

void require(ma_result result, const char *operation) {
    if (result != MA_SUCCESS) throw std::runtime_error(operation);
}

}  // namespace

struct Playback::State {
    explicit State(const Cancel &owner) : cancel(owner) {}

    const Cancel &cancel;
    ma_pcm_rb ring{};
    std::atomic<bool> paused{false};
    std::atomic<int64_t> played{0};
    ma_device device{};
    bool have_ring = false;
    bool have_device = false;

    ~State() {
        if (have_device) ma_device_uninit(&device);
        if (have_ring) ma_pcm_rb_uninit(&ring);
    }

    static void read(ma_device *device, void *output, const void *, ma_uint32 frames) noexcept {
        auto &state = *static_cast<State *>(device->pUserData);
        auto &ring = state.ring;
        auto *samples = static_cast<float *>(output);
        std::memset(samples, 0, frames * sizeof(float));
        if (state.paused.load(std::memory_order_relaxed)) return;
        while (frames > 0 && !state.cancel.requested()) {
            ma_uint32 count = frames;
            void *source = nullptr;
            if (ma_pcm_rb_acquire_read(&ring, &count, &source) != MA_SUCCESS || count == 0) break;
            std::memcpy(samples, source, count * sizeof(float));
            if (ma_pcm_rb_commit_read(&ring, count) != MA_SUCCESS) break;
            state.played.fetch_add(count, std::memory_order_relaxed);
            frames -= count;
            samples += count;
        }
    }
};

Playback::Playback(const Cancel &cancel, int output_rate) : state_(std::make_unique<State>(cancel)) {
    require(ma_pcm_rb_init(ma_format_f32, 1, sample_rate, nullptr, nullptr, &state_->ring),
            "could not allocate the audio playback ring");
    state_->have_ring = true;
    auto config = ma_device_config_init(ma_device_type_playback);
    config.playback.format = ma_format_f32;
    config.playback.channels = 1;
    config.sampleRate = output_rate;
    config.periodSizeInMilliseconds = 20;
    config.dataCallback = State::read;
    config.pUserData = state_.get();
    require(ma_device_init(nullptr, &config, &state_->device), "could not open the audio output device");
    state_->have_device = true;
    require(ma_device_start(&state_->device), "could not start the audio output device");
}

Playback::~Playback() = default;

void Playback::write(std::span<const float> samples) {
    const auto &cancel = state_->cancel;
    while (!samples.empty() && !cancel.requested()) {
        ma_uint32 count = static_cast<ma_uint32>(std::min<size_t>(samples.size(), sample_rate));
        void *destination = nullptr;
        require(ma_pcm_rb_acquire_write(&state_->ring, &count, &destination), "audio ring write acquisition failed");
        if (count == 0) {
            if (!ma_device_is_started(&state_->device)) throw std::runtime_error("audio device stopped");
            std::this_thread::sleep_for(2ms);
            continue;
        }
        std::memcpy(destination, samples.data(), count * sizeof(float));
        require(ma_pcm_rb_commit_write(&state_->ring, count), "audio ring write commit failed");
        samples = samples.subspan(count);
    }
}

// A single producer feeds the device without blocking the Flutter isolate.
// Only delivered samples advance the read-along clock, including on underrun.
int Playback::enqueue(std::span<const int16_t> samples) {
    if (!ma_device_is_started(&state_->device)) return -1;
    ma_uint32 count = static_cast<ma_uint32>(samples.size());
    void *destination = nullptr;
    if (ma_pcm_rb_acquire_write(&state_->ring, &count, &destination) != MA_SUCCESS) return -1;
    if (count == 0) return 0;
    auto *output = static_cast<float *>(destination);
    for (ma_uint32 i = 0; i < count; ++i) output[i] = samples[i] / 32768.0f;
    if (ma_pcm_rb_commit_write(&state_->ring, count) != MA_SUCCESS) return -1;
    return static_cast<int>(count);
}

void Playback::pause(bool paused) { state_->paused.store(paused, std::memory_order_relaxed); }

int64_t Playback::position() const {
    return ma_device_is_started(&state_->device) ? state_->played.load(std::memory_order_relaxed) : -1;
}

void Playback::drain() {
    const auto &cancel = state_->cancel;
    while (!cancel.requested() && ma_pcm_rb_available_read(&state_->ring) != 0) {
        if (!ma_device_is_started(&state_->device)) throw std::runtime_error("audio device stopped");
        std::this_thread::sleep_for(2ms);
    }
    // Allow the device to deliver the tail of its current period.
    for (int i = 0; i < 20 && !cancel.requested(); ++i) std::this_thread::sleep_for(2ms);
}

}  // namespace fpai::zonos
