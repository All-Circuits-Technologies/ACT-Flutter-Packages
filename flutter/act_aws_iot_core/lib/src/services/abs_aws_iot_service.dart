// SPDX-FileCopyrightText: 2024 Théo Magne <theo.magne@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';

/// Abstract class for AWS IoT services.
abstract class AbsAwsIotService extends AbsWithLifeCycle {
  /// Logs helper used by the service.
  final LogsHelper logsHelper;

  /// Class constructor.
  ///
  /// The logger is created here, and not in `initLifeCycle`: the subscription service listens to
  /// the streams of the mqtt service from its construction, and the mqtt service logs for the
  /// observers added before it is initialized, so a service may log before it is initialized.
  AbsAwsIotService({required LogsHelper iotManagerLogsHelper, required String logsCategory})
    : logsHelper = iotManagerLogsHelper.createSubLogger(subCategory: logsCategory);
}
