// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_foundation/act_foundation.dart';

/// This exception is thrown at startup when Amplify can't be configured: the Amplify services
/// can't work without it.
class ActAmplifyInitException extends ActException {
  /// Class constructor
  ActAmplifyInitException(super.message);
}
