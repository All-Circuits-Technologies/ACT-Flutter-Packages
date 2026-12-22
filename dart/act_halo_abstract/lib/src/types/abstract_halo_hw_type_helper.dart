// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_foundation/act_foundation.dart';
import 'package:act_halo_abstract/src/types/halo_hardware_type.dart';

/// Helpful class to manage [HaloHardwareType] enum
abstract class AbstractHaloHwTypeHelper<T> with MixinWithLifeCycleDispose {
  /// The list of hardware services
  final Map<T, HaloHardwareType<T>> hardwareServices;

  /// Class constructor
  AbstractHaloHwTypeHelper({required this.hardwareServices});

  /// Manage the close of all the resources at the end of the class
  /// Need to be called by the owner of the class
  /// It closes all the hardware services
  @override
  Future<void> disposeLifeCycle() async {
    final futures = <Future>[];

    for (final service in hardwareServices.values) {
      futures.add(service.haloHardware.disposeLifeCycle());
    }

    await Future.wait(futures);

    await super.disposeLifeCycle();
  }
}
