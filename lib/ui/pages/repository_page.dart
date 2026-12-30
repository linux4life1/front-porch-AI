// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/providers/auth_state.dart';
import 'package:front_porch_ai/services/backporch/backporch.dart';
import 'package:front_porch_ai/ui/pages/repository/repository.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

class RepositoryPage extends StatelessWidget {
  const RepositoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    context.read<StoopAnalytics>();
    return Consumer<AuthState>(
      builder: (context, auth, _) {
        final showAccount = auth.isLoggedIn && !auth.needsPolicyAcceptance;
        return Scaffold(
          backgroundColor: stoopBg0(context),
          appBar: AppBar(
            flexibleSpace: ThemeChrome.isEmbossed(context) ? SizedBox.expand(child: ThemeChrome.header(context, stoopBg1(context))) : null,
            centerTitle: false,
            titleSpacing: 4,
            elevation: 0,
            shape: Border(bottom: BorderSide(color: stoopBorder(context))),
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('🏡', style: const TextStyle(fontSize: 18)),
                const SizedBox(width: 8),
                Text('The Stoop', style: stoopDisplay(context, size: 20)),
              ],
            ),
            backgroundColor: stoopBg0(context),
            foregroundColor: stoopCream(context),
            actions: [
              if (showAccount) const StoopInboxBell(),
              if (showAccount)
                IconButton(tooltip: 'Account', icon: const Icon(Icons.account_circle_outlined), onPressed: () => showStoopAccountSheet(context)),
            ],
          ),
          body: _body(auth),
        );
      },
    );
  }

  Widget _body(AuthState auth) {
    switch (auth.status) {
      case AuthStatus.unknown:
        return const Center(child: CircularProgressIndicator());
      case AuthStatus.loggedOut:
        return const RepositoryAuthView();
      case AuthStatus.loggedIn:
        if (auth.needsPolicyAcceptance) return const StoopPolicyGate();
        return const StoopSignedIn();
    }
  }
}
