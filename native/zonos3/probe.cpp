// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
#include "zonos_native.h"
#include "miniaudio.h"

#include <linux/filter.h>
#include <linux/seccomp.h>
#include <sched.h>
#include <sys/prctl.h>
#include <sys/syscall.h>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <csignal>
#include <filesystem>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <stdexcept>
#include <string>
#include <thread>
#include <vector>

namespace {
using namespace fpai::zonos;
using namespace std::chrono_literals;
using Clock = std::chrono::steady_clock;

constexpr auto calibration = "I parked the car near the station. Wait by the gate in the rain, and I'll take the last train home.";
constexpr auto alternate = "Did you hear that? Someone just opened the door at the far end.";
constexpr auto reading = "Dr. Lee arrives on December 6, 2026, at 3:45 p.m. She has 27 tickets, and they're only 12 dollars.";

void ensure(bool condition, const std::string &message) {
    if (!condition) throw std::runtime_error(message);
}

void prohibit_subprocesses() {
    // x86-64 Linux: allow native worker threads, but deny process creation
    // and exec for the lifetime of this probe. glibc falls back from clone3
    // to clone when clone3 reports ENOSYS.
    sock_filter rules[] = {
        BPF_STMT(BPF_LD | BPF_W | BPF_ABS, offsetof(seccomp_data, nr)),
        BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, SYS_fork, 0, 1),
        BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ERRNO | EPERM),
        BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, SYS_vfork, 0, 1),
        BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ERRNO | EPERM),
        BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, SYS_execve, 0, 1),
        BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ERRNO | EPERM),
        BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, SYS_execveat, 0, 1),
        BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ERRNO | EPERM),
        BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, SYS_clone3, 0, 1),
        BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ERRNO | ENOSYS),
        BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, SYS_clone, 0, 3),
        BPF_STMT(BPF_LD | BPF_W | BPF_ABS, offsetof(seccomp_data, args[0])),
        BPF_JUMP(BPF_JMP | BPF_JSET | BPF_K, CLONE_THREAD, 1, 0),
        BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ERRNO | EPERM),
        BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ALLOW),
    };
    const sock_fprog filter{static_cast<unsigned short>(std::size(rules)), rules};
    ensure(prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) == 0 &&
           prctl(PR_SET_SECCOMP, SECCOMP_MODE_FILTER, &filter) == 0,
           "could not prohibit subprocesses in ZONOS3 probe");
    std::cout << "subprocess_filter=enabled" << std::endl;
}

Embedding read_voice(Engine &engine, const char *path) {
    auto config = ma_decoder_config_init(ma_format_f32, 1, 0);
    ma_decoder decoder{};
    ensure(ma_decoder_init_file(path, &config, &decoder) == MA_SUCCESS, "cannot open reference WAV");
    struct DecoderGuard {
        ma_decoder &decoder;
        ~DecoderGuard() { ma_decoder_uninit(&decoder); }
    } guard{decoder};
    ma_uint64 frames = 0;
    ensure(ma_decoder_get_length_in_pcm_frames(&decoder, &frames) == MA_SUCCESS &&
           frames > 0 && frames <= decoder.outputSampleRate * 30u, "reference WAV has invalid duration");
    std::vector<float> pcm(frames);
    ma_uint64 count = 0;
    const auto status = ma_decoder_read_pcm_frames(&decoder, pcm.data(), frames, &count);
    ensure((status == MA_SUCCESS || status == MA_AT_END) && count == frames, "failed to decode reference WAV");
    Cancel cancel;
    return engine.embed(pcm, static_cast<int>(decoder.outputSampleRate), cancel);
}

void write_wav(const std::filesystem::path &path, const std::vector<float> &pcm) {
    const auto config = ma_encoder_config_init(ma_encoding_format_wav, ma_format_s16, 1, sample_rate);
    ma_encoder encoder{};
    ensure(ma_encoder_init_file(path.c_str(), &config, &encoder) == MA_SUCCESS, "cannot open output WAV");
    struct EncoderGuard {
        ma_encoder &encoder;
        ~EncoderGuard() { ma_encoder_uninit(&encoder); }
    } guard{encoder};
    std::vector<ma_int16> samples(pcm.size());
    ma_pcm_f32_to_s16(samples.data(), pcm.data(), pcm.size(), ma_dither_mode_none);
    ma_uint64 frames = 0;
    ensure(ma_encoder_write_pcm_frames(&encoder, samples.data(), samples.size(), &frames) == MA_SUCCESS &&
           frames == samples.size(), "failed to save output WAV");
}

double milliseconds(Clock::duration duration) {
    return std::chrono::duration<double, std::milli>(duration).count();
}

struct Take {
    std::vector<float> samples;
    double first_ms = 0;
    double wall_ms = 0;
};

Take take(Engine &engine, const char *text, const Embedding &voice, bool stream, bool play = false) {
    Cancel cancel;
    Take result;
    const auto begin = Clock::now();
    auto device = play ? std::make_unique<Playback>(cancel) : nullptr;
    bool first = true;
    ensure(engine.render(text, voice, 42, stream, cancel, [&](std::span<const float> samples) {
        if (first) {
            result.first_ms = milliseconds(Clock::now() - begin);
            first = false;
        }
        result.samples.insert(result.samples.end(), samples.begin(), samples.end());
        if (device) device->write(samples);
    }), "unexpected cancellation");
    result.wall_ms = milliseconds(Clock::now() - begin);
    ensure(result.samples.size() >= sample_rate &&
           std::all_of(result.samples.begin(), result.samples.end(), [](float s) { return std::isfinite(s); }),
           "missing or non-finite waveform");
    if (device) device->drain();
    return result;
}

void assert_same(const Take &a, const Take &b) {
    ensure(a.samples.size() == b.samples.size(), "offline and streaming lengths differ");
    float max_error = 0;
    for (size_t i = 0; i < a.samples.size(); ++i) {
        max_error = std::max(max_error, std::abs(a.samples[i] - b.samples[i]));
    }
    ensure(max_error <= 0.0001f, "offline and streaming PCM differ");
}

void stop_checks(Engine &engine, const Embedding &voice, const Take &neutral) {
    {
        Cancel cancel;
        Clock::time_point stop;
        std::vector<float> delivered;
        std::jthread stopper([&] {
            std::this_thread::sleep_for(15ms);
            stop = Clock::now();
            cancel.request();
        });
        const bool complete = engine.render(calibration, voice, 42, true, cancel, [&](auto samples) {
            delivered.insert(delivered.end(), samples.begin(), samples.end());
        });
        const auto finished = Clock::now();
        stopper.join();
        const auto wait = milliseconds(finished - stop);
        ensure(!complete && delivered.empty() && wait >= 0 && wait < 1000, "pre-audio Stop failed");
        std::cout << "cancel_before_first_ms=" << wait << '\n';
    }
    {
        Cancel cancel;
        Clock::time_point stop;
        size_t chunks = 0;
        const bool complete = engine.render(calibration, voice, 42, true, cancel, [&](auto samples) {
            ensure(!samples.empty(), "empty PCM event");
            if (++chunks == 1) {
                stop = Clock::now();
                cancel.request();
            }
        });
        const auto wait = milliseconds(Clock::now() - stop);
        ensure(!complete && chunks == 1 && wait < 1000, "mid-stream Stop failed");
        std::cout << "cancel_after_first_ms=" << wait << '\n';
    }
    assert_same(take(engine, calibration, voice, true), neutral);
}

void device_checks(Engine &engine, const AccentBundle &accents, const Embedding &base, const Take &neutral) {
    std::cout << "playback_begin_mono_ms=" << milliseconds(Clock::now().time_since_epoch()) << std::endl;
    for (const auto mode : {"", "accents_en.irish", "accents_en.australian"}) {
        const auto voice = accents.apply(base, mode, *mode == '\0' ? 0.f : 2.f);
        const auto start = Clock::now();
        std::cout << "device_begin " << (*mode == '\0' ? "off" : mode) << ' '
                  << milliseconds(start.time_since_epoch()) << std::endl;
        take(engine, calibration, voice, true, true);
        std::this_thread::sleep_for(350ms);
    }
    std::cout << "queued_stop_begin " << milliseconds(Clock::now().time_since_epoch()) << std::endl;
    {
        Cancel cancel;
        Playback device(cancel);
        // Keep the device alive after Stop while the ring still holds speech.
        const auto first = std::find_if(neutral.samples.begin(), neutral.samples.end(),
            [](float value) { return std::abs(value) > 0.025f; });
        ensure(neutral.samples.end() - first >= sample_rate, "could not find audible Stop fixture");
        device.write({&*first, sample_rate});
        std::this_thread::sleep_for(400ms);
        const auto stop = Clock::now();
        cancel.request();
        std::cout << "queued_stop_issued " << milliseconds(stop.time_since_epoch()) << std::endl;
        std::this_thread::sleep_for(650ms);
    }
    std::cout << "fresh_owner_begin " << milliseconds(Clock::now().time_since_epoch()) << std::endl;
    take(engine, alternate, base, true, true);
    std::this_thread::sleep_for(250ms);
    std::cout << "playback_end_mono_ms=" << milliseconds(Clock::now().time_since_epoch()) << std::endl;
}

void save_embedding(const std::filesystem::path &path, const Embedding &voice) {
    std::ofstream file(path, std::ios::binary);
    file.write(reinterpret_cast<const char *>(voice.data()), sizeof(voice));
    ensure(file.good(), "failed to save embedding probe");
}

}  // namespace

int main(int argc, char **argv) {
    try {
        ensure(argc == 6 || (argc == 7 && std::string_view(argv[6]) == "--device-only"),
               "usage: probe MODEL STEER REFERENCE SECOND_REFERENCE OUTPUT_DIRECTORY [--device-only]");
        prohibit_subprocesses();
        const auto output = std::filesystem::path(argv[5]);
        std::filesystem::create_directories(output);
        Engine engine(argv[1], 4);
        const AccentBundle accents(argv[2]);
        const auto base = read_voice(engine, argv[3]);
        const auto saved = base;
        const auto other = read_voice(engine, argv[4]);
        save_embedding(output / "base.f32", base);
        std::cout << std::fixed << std::setprecision(3);

        const auto neutral = take(engine, calibration, base, false);
        if (argc == 7) {
            device_checks(engine, accents, base, neutral);
            return 0;
        }
        const auto neutral_stream = take(engine, calibration, base, true);
        assert_same(neutral, neutral_stream);
        write_wav(output / "off.wav", neutral.samples);
        for (const auto &[id, _] : accents.directions()) {
            const auto voice = accents.apply(base, id, id.starts_with("accents_l1.") ? 0.5f : 2.f);
            ensure(voice != base && base == saved, "accent did not alter a copied voice embedding");
            const auto name = id.substr(id.find('.') + 1);
            save_embedding(output / (name + ".f32"), voice);
            const auto rendered = take(engine, calibration, voice, false);
            const auto streamed = take(engine, calibration, voice, true);
            assert_same(rendered, streamed);
            ensure(rendered.samples != neutral.samples, "steered audio matches neutral");
            write_wav(output / (name + ".wav"), rendered.samples);
            std::cout << id << " pcm_ms=" << streamed.first_ms << " complete_ms=" << streamed.wall_ms
                      << " frames=" << streamed.samples.size() << '\n';
        }
        ensure(take(engine, calibration, other, true).samples != neutral.samples, "distinct reference has same output");
        assert_same(take(engine, calibration, base, true), neutral);
        stop_checks(engine, base, neutral);
        write_wav(output / "reading.wav", take(engine, reading, base, true).samples);

        std::ofstream timing(output / "warm.csv");
        timing << "iteration,accent,first_pcm_ms,wall_ms,frames\n";
        const std::array<std::string_view, 3> modes{"", "accents_en.irish", "accents_en.australian"};
        for (size_t i = 0; i < 30; ++i) {
            const auto mode = modes[i % modes.size()];
            const auto &reference = i % 2 == 0 ? base : other;
            const auto voice = accents.apply(reference, mode, mode.empty() ? 0.f : 2.f);
            const auto result = take(engine, i % 2 == 0 ? calibration : alternate, voice, true);
            timing << i << ',' << mode << ',' << result.first_ms << ',' << result.wall_ms << ','
                   << result.samples.size() << '\n';
        }

        timing.close();
        device_checks(engine, accents, base, neutral);
        std::cout << "PASS native playback and steering probe\n";
        return 0;
    } catch (const std::exception &error) {
        std::cerr << error.what() << '\n';
        return 1;
    }
}
