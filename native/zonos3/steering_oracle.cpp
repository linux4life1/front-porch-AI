// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
#include "zonos3.h"
#include "zonos3-steer.h"
#include <cmath>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <vector>

static std::vector<float> read(const std::filesystem::path &path) {
    std::vector<float> data(192);
    std::ifstream file(path, std::ios::binary);
    if (!file.read(reinterpret_cast<char *>(data.data()), 192 * sizeof(float)) || file.peek() != EOF) {
        throw std::runtime_error("invalid embedding: " + path.string());
    }
    return data;
}
int main(int argc, char **argv) {
    if (argc != 4) return 2;
    zonos3_model model;
    if (!zonos3_model_load(model, argv[1], false)) return 2;
    zonos3_steer_bundle bundle;
    std::string error;
    if (!zonos3_steer_load(bundle, argv[2], model, error)) {
        std::cerr << error << '\n';
        return 2;
    }
    const auto out = std::filesystem::path(argv[3]);
    const auto reference = read(out / "base.f32");
    bool equal = true;
    for (const auto &direction : bundle.dirs) {
        if ((direction.set != "accents_en" && direction.set != "accents_l1") || direction.hidden) continue;
        auto actual = reference;
        zonos3_steering steering;
        if (!zonos3_steer_resolve(bundle, {{direction.id, direction.set == "accents_l1" ? 0.5f : 2.f}}, {}, 0, 1, &actual, steering, error)) {
            std::cerr << error << '\n';
            return 2;
        }
        const auto observed = read(out / (direction.name + ".f32"));
        float difference = 0;
        for (size_t i = 0; i < actual.size(); ++i) difference = std::max(difference, std::abs(actual[i] - observed[i]));
        std::cout << direction.id << " max_abs_delta=" << difference << '\n';
        equal &= difference <= 1e-6;
    }
    zonos3_model_free(model);
    return equal ? 0 : 1;
}
