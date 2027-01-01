// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
#include "zonos_native.h"

#include "audiocpp.h"
#include "ggml.h"
#include "gguf.h"

#include <algorithm>
#include <cmath>
#include <cstring>
#include <exception>
#include <stdexcept>
#include <string>

namespace fpai::zonos {
namespace {

constexpr auto speaker_artifact = "zonos3_embedding_f32";
// These presets use a single raw speaker direction. The Mandarin preset
// additionally needs hidden-state steering, which this runtime cannot apply.
constexpr std::array<std::string_view, 14> accent_ids{
    "accents_en.irish", "accents_en.australian", "accents_en.american", "accents_en.british",
    "accents_en.indian", "accents_en.scottish", "accents_en.welsh",
    "accents_l1.hin", "accents_l1.spa", "accents_l1.fra", "accents_l1.por",
    "accents_l1.deu", "accents_l1.vie", "accents_l1.pol",
};

int cancelled(void *data) { return static_cast<Cancel *>(data)->requested(); }

void check(audiocpp_status status) {
    if (status == AUDIOCPP_OK) return;
    const char *error = audiocpp_last_error();
    throw std::runtime_error(error && *error ? error : "audio.cpp request failed");
}

template <typename T, void (*Free)(T *)>
using Handle = std::unique_ptr<T, decltype(Free)>;

using Request = Handle<audiocpp_request, audiocpp_request_free>;
using Result = Handle<audiocpp_result, audiocpp_result_free>;

Request request_for(Cancel &cancel) {
    Request request(audiocpp_request_create(), audiocpp_request_free);
    if (!request) throw std::runtime_error("could not allocate audio.cpp request");
    check(audiocpp_request_set_cancel_check(request.get(), cancelled, &cancel));
    return request;
}

void deliver(const audiocpp_result *result, const AudioSink &sink) {
    const float *samples = nullptr;
    size_t frames = 0;
    int rate = 0;
    int channels = 0;
    const auto status = audiocpp_result_audio(result, &samples, &frames, &rate, &channels);
    if (status == AUDIOCPP_ERR_NOT_AVAILABLE) return;
    check(status);
    if (!samples || frames == 0 || rate != sample_rate || channels != 1) {
        throw std::runtime_error("unexpected audio format from ZONOS3");
    }
    sink({samples, frames});
}

struct Stream {
    Cancel &cancel;
    const AudioSink &sink;
    std::exception_ptr error;
};

void on_event(const audiocpp_event *event, void *context) noexcept {
    auto &stream = *static_cast<Stream *>(context);
    if (stream.cancel.requested()) return;
    try {
        deliver(audiocpp_event_as_result(event), stream.sink);
    } catch (...) {
        stream.error = std::current_exception();
        stream.cancel.request();
    }
}

int64_t require_key(const gguf_context *gguf, const char *name, gguf_type type) {
    const int64_t key = gguf_find_key(gguf, name);
    if (key < 0 || gguf_get_kv_type(gguf, key) != type) {
        throw std::runtime_error(std::string("invalid ZONOS3 steering metadata: ") + name);
    }
    return key;
}

int64_t string_array(const gguf_context *gguf, const char *name) {
    const auto key = require_key(gguf, name, GGUF_TYPE_ARRAY);
    if (gguf_get_arr_type(gguf, key) != GGUF_TYPE_STRING) {
        throw std::runtime_error(std::string("not a ZONOS3 string array: ") + name);
    }
    return key;
}

}  // namespace

AccentBundle::AccentBundle(const char *path) {
    ggml_context *tensors = nullptr;
    Handle<gguf_context, gguf_free> gguf(gguf_init_from_file(path, {false, &tensors}), gguf_free);
    Handle<ggml_context, ggml_free> memory(tensors, ggml_free);
    if (!gguf || !memory) throw std::runtime_error("unable to load ZONOS3 steering bundle");

    const auto arch = require_key(gguf.get(), "general.architecture", GGUF_TYPE_STRING);
    const auto dim = require_key(gguf.get(), "zonos3_steer.speaker_dim", GGUF_TYPE_UINT32);
    if (std::string_view(gguf_get_val_str(gguf.get(), arch)) != "zonos3_steer" ||
        gguf_get_val_u32(gguf.get(), dim) != Embedding{}.size()) {
        throw std::runtime_error("incompatible ZONOS3 steering bundle");
    }

    const auto names = string_array(gguf.get(), "zonos3_steer.set.names");
    const auto spaces = string_array(gguf.get(), "zonos3_steer.set.spaces");
    const auto set_count = gguf_get_arr_n(gguf.get(), names);
    if (set_count != gguf_get_arr_n(gguf.get(), spaces)) {
        throw std::runtime_error("mismatched ZONOS3 steering sets");
    }
    for (std::string_view required : {"accents_en", "accents_l1"}) {
        size_t matches = 0;
        for (size_t i = 0; i < set_count; ++i) {
            if (gguf_get_arr_str(gguf.get(), names, i) != required) continue;
            if (std::string_view(gguf_get_arr_str(gguf.get(), spaces, i)) != "raw") {
                throw std::runtime_error("expected raw ZONOS3 accent set");
            }
            ++matches;
        }
        if (matches != 1) throw std::runtime_error("missing or duplicate ZONOS3 accent set");
    }

    // Only the pinned L9 attention directions can be passed to the decode graph.
    const auto sources = require_key(gguf.get(), "zonos3_steer.set.sources", GGUF_TYPE_ARRAY);
    if (gguf_get_arr_type(gguf.get(), sources) != GGUF_TYPE_INT32 || gguf_get_arr_n(gguf.get(), sources) != set_count)
        throw std::runtime_error("invalid ZONOS3 delivery metadata");
    const auto *slots = static_cast<const int32_t *>(gguf_get_arr_data(gguf.get(), sources));
    const auto ids = string_array(gguf.get(), "zonos3_steer.direction.ids");
    for (size_t i = 0; i < gguf_get_arr_n(gguf.get(), ids); ++i) {
        const std::string_view id = gguf_get_arr_str(gguf.get(), ids, i);
        const auto group = id.substr(0, id.find('.'));
        if (group == "delivery" || group == "emotions" || group == "emphasis_nv_nodur") {
            size_t j = 0;
            while (j < set_count && group != gguf_get_arr_str(gguf.get(), names, j)) ++j;
            if (j == set_count || slots[j] != 19 || std::string_view(gguf_get_arr_str(gguf.get(), spaces, j)) != "attnres_source")
                throw std::runtime_error("unsupported ZONOS3 delivery source");
            const auto *tensor = ggml_get_tensor(memory.get(), ("steer.dir." + std::to_string(i)).c_str());
            Delivery values;
            if (!tensor || !tensor->data || tensor->type != GGML_TYPE_F32 || ggml_nelements(tensor) != values.size())
                throw std::runtime_error("invalid ZONOS3 delivery tensor");
            std::memcpy(values.data(), tensor->data, sizeof(values));
            if (!std::all_of(values.begin(), values.end(), [](float v) { return std::isfinite(v); }))
                throw std::runtime_error("invalid ZONOS3 delivery vector");
            delivery_.emplace(id, values);
            continue;
        }
        if (std::find(accent_ids.begin(), accent_ids.end(), id) == accent_ids.end()) continue;
        const auto name = "steer.dir." + std::to_string(i);
        const auto *vector = ggml_get_tensor(memory.get(), name.c_str());
        Embedding values;
        if (!vector || vector->type != GGML_TYPE_F32 || ggml_n_dims(vector) != 1 ||
            ggml_nelements(vector) != static_cast<int64_t>(values.size()) || !vector->data) {
            throw std::runtime_error("invalid ZONOS3 accent steering tensor: " + name);
        }
        std::memcpy(values.data(), vector->data, sizeof(values));
        if (!std::all_of(values.begin(), values.end(), [](float value) { return std::isfinite(value); }) ||
            !directions_.emplace(std::string(id), values).second) {
            throw std::runtime_error("bad or duplicate ZONOS3 accent direction");
        }
    }
    if (directions_.size() != accent_ids.size()) throw std::runtime_error("incomplete ZONOS3 accent bundle");
}

Embedding AccentBundle::apply(const Embedding &base, std::string_view accent, float dose) const {
    if (!std::isfinite(dose) || dose < 0 || dose > 3) throw std::invalid_argument("accent dose out of range");
    if (accent.empty() && dose == 0) return base;
    const auto direction = directions_.find(std::string(accent));
    if (direction == directions_.end()) throw std::invalid_argument("unsupported English accent");
    if (dose == 0) return base;
    // Matches Zyphra's raw-control resolver. Preserve the norm and keep the
    // reference embedding immutable so the next utterance can be neutral.
    Embedding moved{};
    double base_square = 0;
    double moved_square = 0;
    for (size_t i = 0; i < base.size(); ++i) {
        moved[i] = dose * direction->second[i];
        moved[i] += base[i];
        base_square += static_cast<double>(base[i]) * base[i];
        moved_square += static_cast<double>(moved[i]) * moved[i];
    }
    const float scale = static_cast<float>(std::sqrt(base_square) / std::max(std::sqrt(moved_square), 1e-8));
    for (float &value : moved) value *= scale;
    return moved;
}

std::optional<Delivery> AccentBundle::delivery(std::string_view id, float dose) const {
    const auto it = delivery_.find(std::string(id));
    if (!std::isfinite(dose) || std::abs(dose) > 4)
        throw std::invalid_argument("unsupported ZONOS3 delivery");
    if (it == delivery_.end()) return std::nullopt;
    Delivery delta = it->second;
    for (auto &v : delta) v *= dose;
    return delta;
}

struct Engine::State {
    Handle<audiocpp_registry, audiocpp_registry_free> registry{nullptr, audiocpp_registry_free};
    Handle<audiocpp_model, audiocpp_model_free> model{nullptr, audiocpp_model_free};
    Handle<audiocpp_session, audiocpp_session_free> session{nullptr, audiocpp_session_free};
    int threads = 1;
    bool streaming = false;

    audiocpp_session *prepare(bool live) {
        if (session && streaming == live) return session.get();
        session.reset();
        audiocpp_session *next = nullptr;
        const audiocpp_backend_config backend{"cpu", 0, threads};
        check(audiocpp_session_create(model.get(), "clon", live ? "streaming" : "offline", &backend, nullptr, &next));
        streaming = live;
        session.reset(next);
        return session.get();
    }
};

Engine::Engine(const char *model_path, int threads) : state_(std::make_unique<State>()) {
    if (threads < 1) throw std::invalid_argument("invalid ZONOS3 worker count");
    audiocpp_registry *registry = nullptr;
    check(audiocpp_registry_create(nullptr, &registry));
    state_->registry.reset(registry);
    audiocpp_model *model = nullptr;
    const audiocpp_model_config model_config{"zonos3", nullptr, nullptr, nullptr};
    check(audiocpp_model_load(registry, model_path, &model_config, nullptr, &model));
    state_->model.reset(model);
    if (!audiocpp_model_supports(model, "clon", "streaming") ||
        !audiocpp_model_supports(model, "clon", "offline")) {
        throw std::runtime_error("the ZONOS3 model needs both streaming and offline playback");
    }
    state_->threads = threads;
}

Engine::~Engine() = default;

Embedding Engine::embed(std::span<const float> reference, int rate, Cancel &cancel) {
    if (rate < 8000 || rate > 48000 || reference.size() < static_cast<size_t>(rate) ||
        reference.size() > static_cast<size_t>(30 * rate)) {
        throw std::invalid_argument("reference must have 1–30 seconds of mono PCM");
    }
    auto request = request_for(cancel);
    check(audiocpp_request_set_text(request.get(), "Voice reference.", "en_us"));
    check(audiocpp_request_set_option(request.get(), "encode_reference_only", "true"));
    check(audiocpp_request_set_voice_audio(request.get(), reference.data(), reference.size(), rate, 1));
    audiocpp_result *output = nullptr;
    check(audiocpp_session_run(state_->prepare(false), request.get(), &output));
    Result result(output, audiocpp_result_free);

    const void *npy = nullptr;
    size_t bytes = 0;
    audiocpp_artifact_kind kind{};
    check(audiocpp_result_artifact(result.get(), 0, &kind, nullptr, &npy, &bytes));
    Embedding embedding;
    const auto *data = static_cast<const unsigned char *>(npy);
    // The backend produces a NumPy v1.0 little-endian float32 embedding.
    if (kind != AUDIOCPP_ARTIFACT_SPEAKER_EMBEDDING || bytes < 10 + sizeof(embedding) ||
        std::memcmp(data, "\x93NUMPY\x01\x00", 8) != 0 ||
        10u + data[8] + (static_cast<size_t>(data[9]) << 8) + sizeof(embedding) != bytes) {
        throw std::runtime_error("invalid speaker embedding returned by audio.cpp");
    }
    std::memcpy(embedding.data(), data + bytes - sizeof(embedding), sizeof(embedding));
    return embedding;
}

bool Engine::render(const char *text, const Embedding &embedding, uint32_t seed,
                    bool streaming, Cancel &cancel, const AudioSink &sink, const Delivery *delivery) {
    auto request = request_for(cancel);
    check(audiocpp_request_set_text(request.get(), text, "en_us"));
    // With an unknown speaking rate the Mini checkpoint can continue a
    // short line with unrelated speech. Condition the model before decode
    // rather than trimming its output. The bucket is in UTF-8 bytes/sec,
    // so only use these English rates for short ASCII phrases.
    const std::string_view line(text);
    if (!line.empty() && line.size() <= 32 && std::all_of(line.begin(), line.end(), [](unsigned char c) { return c < 128; })) {
        // Leave room for the held final vowel in a short exclamation.
        const bool extra_time = line.size() <= 6 || line.back() == '!';
        check(audiocpp_request_set_option(request.get(), "speaking_rate_bps", extra_time ? "8" : "10"));
    }
    const auto seed_text = std::to_string(seed);
    check(audiocpp_request_set_option(request.get(), "seed", seed_text.c_str()));
    check(audiocpp_request_add_artifact(request.get(), AUDIOCPP_ARTIFACT_SPEAKER_EMBEDDING,
        speaker_artifact, embedding.data(), sizeof(embedding), nullptr));

    if (delivery) check(audiocpp_request_add_artifact(request.get(), AUDIOCPP_ARTIFACT_STYLE_EMBEDDING,
        "zonos3_delivery_f32", delivery->data(), sizeof(*delivery), nullptr));
    auto *session = state_->prepare(streaming);
    audiocpp_result *output = nullptr;
    if (streaming) {
        Stream stream{cancel, sink, {}};
        check(audiocpp_stream_set_event_callback(session, on_event, &stream));
        const auto status = audiocpp_stream_start(session, request.get());
        // Preserve the start error before removing the borrowed callback.
        std::string error;
        if (status != AUDIOCPP_OK && !cancel.requested()) error = audiocpp_last_error();
        check(audiocpp_stream_set_event_callback(session, nullptr, nullptr));
        if (stream.error) std::rethrow_exception(stream.error);
        if (!error.empty()) throw std::runtime_error(error);
        if (cancel.requested()) {
            check(audiocpp_stream_reset(session));
            return false;
        }
        check(audiocpp_stream_finish(session, &output));
        Result result(output, audiocpp_result_free);
        return true;
    }

    const auto status = audiocpp_session_run(session, request.get(), &output);
    Result result(output, audiocpp_result_free);
    if (cancel.requested()) return false;
    check(status);
    deliver(result.get(), sink);
    return true;
}

}  // namespace fpai::zonos
