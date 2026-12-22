// SPDX-FileCopyrightText: 2024 Théo Magne <theo.magne@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_aws_iot_core/src/aws_iot_mqtt_sub_watcher.dart';
import 'package:act_aws_iot_core/src/types/aws_iot_mqtt_sub_event.dart';
import 'package:act_dart_utility/act_dart_utility.dart';

/// This class is responsible for handling the messages and events received by the subscription
class AwsIotMqttSubHandler extends SharedHandler {
  /// This is the stream subscription to the messages.
  final StreamSubscription<String> _onMsgStreamSub;

  /// This is the stream subscription to the events.
  final StreamSubscription<AwsIotMqttSubEvent>? _onEventStreamSub;

  /// Class constructor
  AwsIotMqttSubHandler({
    required AwsIotMqttSubWatcher sharedWatcher,
    required Function(String) onMsgCb,
    Function(AwsIotMqttSubEvent)? onEventCb,
  }) : _onMsgStreamSub = sharedWatcher.onMsgStream.listen(onMsgCb),
       _onEventStreamSub = onEventCb == null ? null : sharedWatcher.onEventStream.listen(onEventCb),
       super(sharedWatcher);

  /// Call this method to close the handler.
  @override
  Future<void> disposeLifeCycle() async {
    await _onMsgStreamSub.cancel();
    await _onEventStreamSub?.cancel();
    await super.disposeLifeCycle();
  }
}
