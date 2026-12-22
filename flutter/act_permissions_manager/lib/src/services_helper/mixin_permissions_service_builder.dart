// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_permissions_manager/src/permissions_manager.dart';
import 'package:act_permissions_manager/src/services_helper/mixin_permissions_service.dart';

/// This contains the dependencies needed by the [MPermissionsService] when using the mixin on
/// AbstractManager
mixin MPermissionsServiceBuilder<T extends AbsWithLifeCycle> on AbsLifeCycleFactory<T> {
  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  @override
  Iterable<Type> dependsOn() => [PermissionsManager];
}
