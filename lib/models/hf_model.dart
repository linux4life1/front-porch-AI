// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

import 'package:front_porch_ai/models/hf_quant.dart';

enum QuantType {
  q2K('Q2_K', 0.39),
  q3K('Q3_K', 0.51),
  q4_0('Q4_0', 0.53),
  q4K('Q4_K', 0.56),
  q5_0('Q5_0', 0.66),
  q5K('Q5_K', 0.69),
  q6K('Q6_K', 0.80),
  q8_0('Q8_0', 0.99),

  iq2XXS('IQ2_XXS', 0.31),
  iq2XS('IQ2_XS', 0.36),
  iq3XXS('IQ3_XXS', 0.41),
  iq3XS('IQ3_XS', 0.44),
  iq3S('IQ3_S', 0.46),
  iq3M('IQ3_M', 0.48),
  iq4X('IQ4_X', 0.49),
  iq4N('IQ4_NLS', 0.51),
  iq4XL('IQ4_XL', 0.53),
  iq4S('IQ4_S', 0.53),
  iq4M('IQ4_M', 0.56),
  iq5X('IQ5_X', 0.61),
  iq5S('IQ5_S', 0.63),
  iq5M('IQ5_M', 0.66),
  iq6M('IQ6_M', 0.75),

  i2S('I2_S', 0.28),
  i3S('I3_S', 0.41),
  i4('I4', 0.50),
  i8('I8', 1.00),

  fp16('FP16', 2.0),
  fp32('FP32', 4.0),

  unknown('Unknown', 0.0);

  final String label;
  final double bytesPerParam;

  const QuantType(this.label, this.bytesPerParam);

  static QuantType fromFilename(String filename) {
    final upper = filename.split(RegExp(r'[/\\]')).last.toUpperCase();
    bool token(String t) => RegExp('(^|[^A-Z0-9])$t([^A-Z0-9]|\$)').hasMatch(upper);

    if (upper.contains('Q4_K_M') || upper.contains('Q4KM')) return q4K;
    if (upper.contains('Q4_K_S') || upper.contains('Q4KS')) return q4K;
    if (upper.contains('Q4_K')) return q4K;
    if (upper.contains('Q5_K_M') || upper.contains('Q5KM')) return q5K;
    if (upper.contains('Q5_K_S') || upper.contains('Q5KS')) return q5K;
    if (upper.contains('Q5_K')) return q5K;
    if (upper.contains('Q3_K_M') || upper.contains('Q3KM')) return q3K;
    if (upper.contains('Q3_K_S') || upper.contains('Q3KS')) return q3K;
    if (upper.contains('Q3_K_L') || upper.contains('Q3KL')) return q3K;
    if (upper.contains('Q3_K')) return q3K;
    if (upper.contains('Q2_K')) return q2K;
    if (upper.contains('Q6_K')) return q6K;

    if (upper.contains('IQ2_XXS')) return iq2XXS;
    if (upper.contains('IQ2_XS')) return iq2XS;
    if (upper.contains('IQ3_XXS')) return iq3XXS;
    if (upper.contains('IQ3_XS')) return iq3XS;
    if (upper.contains('IQ3_S')) return iq3S;
    if (upper.contains('IQ3_M')) return iq3M;
    if (upper.contains('IQ4_XL')) return iq4XL;
    if (upper.contains('IQ4_NLS')) return iq4N;
    if (upper.contains('IQ4_X')) return iq4X;
    if (upper.contains('IQ4_S')) return iq4S;
    if (upper.contains('IQ4_M')) return iq4M;
    if (upper.contains('IQ5_X')) return iq5X;
    if (upper.contains('IQ5_S')) return iq5S;
    if (upper.contains('IQ5_M')) return iq5M;
    if (upper.contains('IQ6_M')) return iq6M;

    if (token('I2_S')) return i2S;
    if (token('I3_S')) return i3S;
    if (token('I4')) return i4;
    if (token('I8')) return i8;

    if (upper.contains('Q8_0')) return q8_0;
    if (upper.contains('Q6')) return q6K;
    if (upper.contains('Q5_0')) return q5_0;
    if (upper.contains('Q5')) return q5K;
    if (upper.contains('Q4_0')) return q4_0;
    if (upper.contains('Q4')) return q4K;
    if (upper.contains('Q3')) return q3K;
    if (upper.contains('Q2')) return q2K;

    if (upper.contains('FP16') || upper.contains('F16')) return fp16;
    if (upper.contains('FP32') || upper.contains('F32')) return fp32;

    return unknown;
  }

  String get colorCategory {
    if (bytesPerParam >= 1.5) return 'red'; // FP16/FP32
    if (bytesPerParam >= 0.9) return 'orange'; // Q8
    if (bytesPerParam >= 0.7) return 'yellow'; // Q6, Q5K
    if (bytesPerParam >= 0.55) return 'green'; // Q5, Q4K
    if (bytesPerParam >= 0.45) return 'blue'; // Q4, Q3K
    return 'purple'; // Q3, Q2, IQ variants
  }
}

enum VramFitStatus {
  fits,

  tight,

  exceeds;

  String get color {
    switch (this) {
      case fits:
        return 'green';
      case tight:
        return 'yellow';
      case exceeds:
        return 'red';
    }
  }

  String description(int neededMb, int availableMb) {
    switch (this) {
      case fits:
        final headroom = ((availableMb - neededMb) / 1024).toStringAsFixed(1);
        return '$headroom GB free after loading';
      case tight:
        final headroom = ((availableMb - neededMb) / 1024).toStringAsFixed(1);
        return 'Only $headroom GB free — may be tight';
      case exceeds:
        final overage = ((neededMb - availableMb) / 1024).toStringAsFixed(1);
        return '$overage GB over your VRAM';
    }
  }
}

class HFModelFile {
  final String filename;

  final String downloadUrl;

  final int sizeBytes;

  final String repoId;

  final QuantType quantType;

  final double? paramCountB;

  final String? architecture;

  final String? sha256;

  String get basename => filename.split('/').last;

  bool get isProjector => basename.toLowerCase().contains('mmproj');

  String get localFilename => isProjector ? '${repoId.split('/').last}.$basename' : basename;

  double get sizeMb => (sizeBytes / (1024 * 1024));

  double get sizeGb => sizeMb / 1024;

  String get sizeDisplay {
    if (sizeGb >= 1.0) {
      return '${sizeGb.toStringAsFixed(2)} GB';
    }
    return '${sizeMb.toStringAsFixed(1)} MB';
  }

  HFModelFile({
    required this.filename,
    required this.downloadUrl,
    required this.sizeBytes,
    required this.repoId,
    this.paramCountB,
    this.architecture,
    this.sha256,
  }) : quantType = QuantType.fromFilename(filename);

  factory HFModelFile.fromApiMap(Map<String, dynamic> map, String repoId, {String baseUrl = 'https://huggingface.co'}) {
    final path = map['path'] as String? ?? '';
    final size = (map['size'] as num?)?.toInt() ?? 0;

    final downloadUrl = '$baseUrl/$repoId/resolve/main/$path';

    double? params;
    try {
      params = _extractParamCount(path);
    } catch (_) {
      final quant = QuantType.fromFilename(path);
      if (quant.bytesPerParam > 0) {
        params = (size / (quant.bytesPerParam * 1e9));
      }
    }

    final arch = _detectArchitecture(path);

    final lfs = map['lfs'];
    final oid = lfs is Map ? lfs['oid'] : null;

    return HFModelFile(
      filename: path,
      downloadUrl: downloadUrl,
      sizeBytes: size,
      repoId: repoId,
      paramCountB: params,
      architecture: arch,
      sha256: oid is String && oid.length == 64 ? oid : null,
    );
  }

  static double? _extractParamCount(String filename) {
    final pattern = RegExp(r'(\d+\.?\d*)\s*B', caseSensitive: false);
    final match = pattern.firstMatch(filename);
    if (match != null) {
      return double.tryParse(match.group(1)!);
    }
    return null;
  }

  static String? _detectArchitecture(String filename) {
    final lower = filename.toLowerCase();
    if (lower.contains('llama')) return 'llama';
    if (lower.contains('mistral')) return 'mistral';
    if (lower.contains('mixtral')) return 'mixtral';
    if (lower.contains('gemma')) return 'gemma';
    if (lower.contains('phi')) return 'phi';
    if (lower.contains('qwen')) return 'qwen';
    if (lower.contains('yi-') || lower.contains('_yi_')) return 'yi';
    if (lower.contains('command-r')) return 'command-r';
    if (lower.contains('mpt')) return 'mpt';
    if (lower.contains('falcon')) return 'falcon';
    return null;
  }

  @override
  String toString() => 'HFModelFile($filename, $sizeDisplay, $quantType)';
}

class HFModel {
  final String id;

  final String author;

  String get name => id.split('/').last;

  final int likes;

  final int downloads;

  final List<String> tags;

  final String? description;

  final bool hasPipelineTag;

  final String? pipelineTag;

  final List<HFModelFile> files;

  final HfFilesProblem? filesProblem;

  HFModel({
    required this.id,
    required this.author,
    this.likes = 0,
    this.downloads = 0,
    this.tags = const [],
    this.description,
    this.hasPipelineTag = false,
    this.pipelineTag,
    this.files = const [],
    this.filesProblem,
  });

  factory HFModel.fromSearchResult(Map<String, dynamic> map) {
    final modelId = map['id'] as String? ?? '';
    final author = map['author'] as String? ?? modelId.split('/').first;
    final tags = (map['tags'] as List<dynamic>?)?.cast<String>() ?? [];

    return HFModel(
      id: modelId,
      author: author,
      likes: (map['likes'] as num?)?.toInt() ?? 0,
      downloads: (map['downloads'] as num?)?.toInt() ?? 0,
      tags: tags,
      description: map['description'] as String?,
      hasPipelineTag: tags.contains('text-generation'),
      pipelineTag: map['pipeline_tag'] as String?,
    );
  }

  static const Set<String> _roleplayTags = {
    'roleplay',
    'role-play',
    'rp',
    'erp',
    'nsfw',
    'not-for-all-audiences',
    'creative-writing',
  };

  bool get isRoleplay => tags.any((t) => _roleplayTags.contains(t.toLowerCase()));

  String get downloadsDisplay {
    if (downloads >= 1000000) {
      return '${(downloads / 1000000).toStringAsFixed(1)}M';
    } else if (downloads >= 1000) {
      return '${(downloads / 1000).toStringAsFixed(1)}K';
    }
    return downloads.toString();
  }

  String get likesDisplay {
    if (likes >= 1000) {
      return '${(likes / 1000).toStringAsFixed(1)}K';
    }
    return likes.toString();
  }

  HFModel withFiles(List<HFModelFile> newFiles, {HfFilesProblem? problem}) {
    return HFModel(
      id: id,
      author: author,
      likes: likes,
      downloads: downloads,
      tags: tags,
      description: description,
      hasPipelineTag: hasPipelineTag,
      pipelineTag: pipelineTag,
      files: List.unmodifiable(newFiles),
      filesProblem: problem,
    );
  }

  @override
  String toString() => 'HFModel($id, ${files.length} files, $likes likes)';
}
