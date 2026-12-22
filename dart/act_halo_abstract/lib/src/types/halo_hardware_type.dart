// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_halo_abstract/src/abstract_halo_hardware.dart';
import 'package:equatable/equatable.dart';

/// This defines the kind of supported hardware layer
class HaloHardwareType<T> extends Equatable {
  /// The type of hardware
  final T type;

  /// The hardware layer
  final AbstractHaloHardware haloHardware;

  /// Class constructor
  const HaloHardwareType({required this.type, required this.haloHardware});

  /// Class properties
  @override
  List<Object?> get props => [type, haloHardware];
}
