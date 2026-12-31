// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
#pragma once

#include <array>
#include <atomic>
#include <cstddef>
#include <cstdint>
#include <functional>
#include <map>
#include <memory>
#include <optional>
#include <span>
#include <string>
#include <string_view>

namespace fpai::zonos {

constexpr int sample_rate = 44100;
using Embedding = std::array<float, 192>;
using Delivery = std::array<float, 1024>;
using AudioSink = std::function<void(std::span<const float>)>;

class Cancel {
public:
    void request() { requested_.store(true, std::memory_order_relaxed); }
    bool requested() const { return requested_.load(std::memory_order_relaxed); }

private:
    std::atomic<bool> requested_{false};
};

class AccentBundle {
public:
    explicit AccentBundle(const char *path);
    const std::map<std::string, Embedding> &directions() const { return directions_; }
    std::optional<Delivery> delivery(std::string_view id, float dose) const;
    Embedding apply(const Embedding &base, std::string_view accent, float dose) const;

private:
    std::map<std::string, Embedding> directions_;
    std::map<std::string, Delivery> delivery_;
};

class Engine {
public:
    Engine(const char *model_path, int threads);
    ~Engine();
    Engine(const Engine &) = delete;
    Engine &operator=(const Engine &) = delete;

    Embedding embed(std::span<const float> reference, int rate, Cancel &cancel);
    // One caller owns a session until render returns. Only Cancel may be used
    // from a different thread. The sink borrows samples for that call.
    bool render(const char *text, const Embedding &embedding, uint32_t seed,
                bool streaming, Cancel &cancel, const AudioSink &sink, const Delivery *delivery = nullptr);

private:
    struct State;
    std::unique_ptr<State> state_;
};

class Playback {
public:
    explicit Playback(const Cancel &cancel, int output_rate = sample_rate);
    ~Playback();
    Playback(const Playback &) = delete;
    Playback &operator=(const Playback &) = delete;

    void write(std::span<const float> samples);
    void drain();
    int enqueue(std::span<const int16_t> samples);
    void pause(bool paused);
    int64_t position() const;

private:
    struct State;
    std::unique_ptr<State> state_;
};

}  // namespace fpai::zonos
