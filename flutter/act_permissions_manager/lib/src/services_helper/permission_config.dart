// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_permissions_manager/src/element/permission_element.dart';
import 'package:equatable/equatable.dart';

/// Contains useful information to describe the permission to verify
class PermissionConfig extends Equatable {
  /// The permission element
  final PermissionElement element;

  /// Say if we need to check rationale when asking for permission
  final bool whenAskingCheckRationale;

  /// Say if we need to go to settings page when asking for permission
  final bool whenAskingForceGoToSettings;

  /// The permissions list, this permission depends on
  final List<PermissionElement> whenAskingDependsOn;

  /// Class constructor
  const PermissionConfig({
    required this.element,
    this.whenAskingCheckRationale = false,
    this.whenAskingForceGoToSettings = false,
    this.whenAskingDependsOn = const [],
  });

  /// Class properties
  @override
  List<Object?> get props => [
    element,
    whenAskingCheckRationale,
    whenAskingForceGoToSettings,
    whenAskingDependsOn,
  ];
}
