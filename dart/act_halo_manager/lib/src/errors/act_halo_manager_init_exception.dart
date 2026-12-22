// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_foundation/act_foundation.dart';

/// This exception is thrown at startup when the HALO manager can't be initialized: the HALO
/// features can't work without its configuration.
class ActHaloManagerInitException extends ActException {
  /// Class constructor
  ActHaloManagerInitException(super.message);
}
