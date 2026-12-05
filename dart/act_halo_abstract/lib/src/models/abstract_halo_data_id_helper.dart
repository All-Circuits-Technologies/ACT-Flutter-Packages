// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_halo_abstract/src/models/halo_data_id.dart';

/// Defines the HALO data ID helper to list all the data ID managed
abstract class AbstractHaloDataIdHelper<T> {
  /// This is the [dataIds] linked to the value
  final Map<T, HaloDataId<T>> dataIds;

  /// Class constructor
  AbstractHaloDataIdHelper({required this.dataIds});
}
