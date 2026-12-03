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

enum LoginStatus { success, invalidCredentials, totpRequired, lockedOut, rateLimited, notSetUp }

enum SetupStatus { success, alreadyConfigured, invalidInput, tokenRequired, invalidToken, rateLimited }

class LoginResult {
  const LoginResult(this.status, {this.token, this.retryAfterSeconds});
  final LoginStatus status;
  final String? token; // raw session cookie token on success
  final int? retryAfterSeconds;
}

class TotpEnrollment {
  const TotpEnrollment(this.secret, this.provisioningUri);
  final String secret;
  final String provisioningUri;
}

enum CredentialChangeStatus {
  success,
  invalidCurrentPassword,
  totpRequired,
  invalidInput,
  notSetUp,
  lockedOut,

  alreadyEnabled,
}

class TotpBeginResult {
  const TotpBeginResult(this.status, {this.enrollment});
  final CredentialChangeStatus status;
  final TotpEnrollment? enrollment;
}

class TotpConfirmResult {
  const TotpConfirmResult(this.status, {this.recoveryCodes});
  final CredentialChangeStatus status;
  final List<String>? recoveryCodes;
}
