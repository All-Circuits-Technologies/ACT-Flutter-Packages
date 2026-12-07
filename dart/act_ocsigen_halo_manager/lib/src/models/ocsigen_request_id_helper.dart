// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_foundation/act_foundation.dart';
import 'package:act_halo_abstract/act_halo_abstract.dart';
import 'package:act_ocsigen_halo_manager/src/models/ocsigen_request_id.dart';

/// Helpful class to manage [OcsigenRequestId] enum
class OcsigenRequestIdHelper extends AbstractHaloRequestIdHelper {
  /// Class constructor
  ///
  /// [childRequests] contains the requests defined by the derived class, those requests will
  /// overwrite the OCSIGEN requests; the overwritten ids are logged with [logger]
  OcsigenRequestIdHelper({
    Map<int, MixinHaloRequestId> childRequests = const {},
    super.overriddenExecutionTimeout = const {},
    super.defaultRequestTimeout,
    MixinActLogger? logger,
  }) : super(
         requestIds: _generateOcsigenRequestElement(childRequests: childRequests, logger: logger),
       );

  /// Generate the requests ids linked to OCSIGEN
  static Map<int, MixinHaloRequestId> _generateOcsigenRequestElement({
    required Map<int, MixinHaloRequestId> childRequests,
    required MixinActLogger? logger,
  }) {
    final elementRequests = <int, MixinHaloRequestId>{};

    for (final ocsigenRequest in OcsigenRequestId.values) {
      final uniqueId = ocsigenRequest.uniqueId;

      elementRequests[uniqueId] = ocsigenRequest;
    }

    return AbstractHaloRequestIdHelper.mergeRequestElement(
      elementRequests: elementRequests,
      toOverwriteWith: childRequests,
      logger: logger,
    );
  }
}
