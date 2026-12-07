// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_foundation/act_foundation.dart';

/// Abstract class for all the component of hardware layers
///
/// The owner of a component releases it with [disposeLifeCycle].
abstract class AbstractHaloComponentHardware with MixinWithLifeCycleDispose;
