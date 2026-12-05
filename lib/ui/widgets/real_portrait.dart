// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/services/services.dart';

class RealPortrait extends StatelessWidget {
  const RealPortrait({super.key, required this.file, required this.portrait, required this.noPortrait});

  final File? file;
  final Widget Function(BuildContext context, File file) portrait;
  final WidgetBuilder noPortrait;

  @override
  Widget build(BuildContext context) {
    final f = file;
    if (f == null) return noPortrait(context);
    final epoch = context.select<CharacterRepository?, int>((repo) => repo?.coverEpoch ?? 0);
    return FutureBuilder<bool>(
      key: ValueKey('${f.path}|$epoch'),
      future: PlaceholderPortraitProbe.check(f, version: epoch),
      initialData: PlaceholderPortraitProbe.known(f, version: epoch),
      builder: (context, placeholder) => placeholder.data == false ? portrait(context, f) : noPortrait(context),
    );
  }
}
