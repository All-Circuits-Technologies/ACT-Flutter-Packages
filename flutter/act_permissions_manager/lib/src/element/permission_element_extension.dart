// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_permissions_manager/src/element/permission_element.dart';
import 'package:act_permissions_manager/src/element/permission_element_helper.dart';
import 'package:permission_handler/permission_handler.dart' as permission_handler;

/// Extension of the [PermissionElement] Enum
extension PermissionElementExtension on PermissionElement {
  /// Maximum version of Android where location is required for BLE scan
  static const int androidBleWithLocationMaxVersion = 31;

  /// Return the library [permission_handler.Permission] attached to the
  /// [PermissionElement]
  List<permission_handler.Permission> get permissions =>
      PermissionElementHelper.getPermissions(this);
}
