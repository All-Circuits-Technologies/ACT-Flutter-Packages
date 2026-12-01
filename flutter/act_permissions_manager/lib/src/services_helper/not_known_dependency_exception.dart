// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_permissions_manager/src/element/permission_element.dart';

/// This exception is raised when a permission element say it depends of an unknown dependency
class NotKnownDependencyException implements Exception {
  /// The unknown permission element
  PermissionElement permissionElement;

  /// Class constructor
  NotKnownDependencyException(this.permissionElement) : super();
}
