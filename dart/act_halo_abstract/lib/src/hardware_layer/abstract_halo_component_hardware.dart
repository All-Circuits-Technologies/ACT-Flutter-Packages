// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:meta/meta.dart';

/// Abstract class for all the component of hardware layers
abstract class AbstractHaloComponentHardware {
  /// {@template act_halo_abstract.AbstractHaloComponentHardware.close}
  /// Manage the close of all the resources at the end of the class
  /// Need to be called by the owner of the class
  /// {@endtemplate}
  @mustCallSuper
  Future<void> close();
}
