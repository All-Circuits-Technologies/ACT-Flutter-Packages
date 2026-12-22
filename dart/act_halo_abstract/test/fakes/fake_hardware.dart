// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_halo_abstract/act_halo_abstract.dart';

/// The attributes of a device which answers whatever the test asks it to.
class FakeAttributeHardware extends AbstractHaloAttributeHardware {
  /// True once the component has been closed.
  bool isClosed;

  /// Class constructor
  FakeAttributeHardware() : isClosed = false;

  /// Pushes [packet] the way the device pushes an updated attribute.
  void pushNewValue(HaloPacket packet) => attributeNewValueCtrl.add(packet);

  /// Accepts the packet without sending it anywhere.
  @override
  Future<HaloErrorType> writeAttribute({required HaloPacket packet}) async => HaloErrorType.noError;

  /// Answers a communication error: the fake holds no attribute.
  @override
  Future<ResultWithRequiredValue<HaloErrorType, HaloPacket>> readAttribute({
    required HaloDataId dataId,
  }) async => const ResultWithRequiredValue(status: HaloErrorType.commError);

  /// Accepts the subscription without doing anything.
  @override
  Future<HaloErrorType> subAttribute({required HaloDataId dataId}) async => HaloErrorType.noError;

  /// Accepts the unsubscription without doing anything.
  @override
  Future<HaloErrorType> unSubAttribute({required HaloDataId dataId}) async => HaloErrorType.noError;

  /// Remembers that the component was closed, then closes it.
  @override
  Future<void> disposeLifeCycle() async {
    isClosed = true;

    await super.disposeLifeCycle();
  }
}

/// The instant data of a device which answers whatever the test asks it to.
class FakeInstantDataHardware extends AbstractHaloInstantDataHardware {
  /// True once the component has been closed.
  bool isClosed;

  /// Class constructor
  FakeInstantDataHardware() : isClosed = false;

  /// Pushes [packet] the way the device pushes updated instant data.
  void pushNewValue(HaloPacket packet) => instantDataNewValueCtrl.add(packet);

  /// Accepts the packet without sending it anywhere.
  @override
  Future<HaloErrorType> writeInstantData({required HaloPacket packet}) async =>
      HaloErrorType.noError;

  /// Answers a communication error: the fake holds no instant data.
  @override
  Future<ResultWithRequiredValue<HaloErrorType, HaloPacket>> readInstantData({
    required HaloDataId dataId,
  }) async => const ResultWithRequiredValue(status: HaloErrorType.commError);

  /// Accepts the subscription without doing anything.
  @override
  Future<HaloErrorType> subInstantData({required HaloDataId dataId}) async => HaloErrorType.noError;

  /// Accepts the unsubscription without doing anything.
  @override
  Future<HaloErrorType> unSubInstantData({required HaloDataId dataId}) async =>
      HaloErrorType.noError;

  /// Remembers that the component was closed, then closes it.
  @override
  Future<void> disposeLifeCycle() async {
    isClosed = true;

    await super.disposeLifeCycle();
  }
}

/// The record data of a device which answers whatever the test asks it to.
class FakeRecordDataHardware extends AbstractHaloRecordDataHardware {
  /// True once the component has been closed.
  bool isClosed;

  /// Class constructor
  FakeRecordDataHardware() : isClosed = false;

  /// Pushes [packet] the way the device pushes a new record.
  void pushNewValue(HaloRecordPacket packet) => recordDataNewValueCtrl.add(packet);

  /// Pushes [key] the way the device pushes the key of a new record.
  void pushNewKey(HaloRecordKey key) => recordKeysNewValueCtrl.add(key);

  /// Accepts the subscription without doing anything.
  @override
  Future<HaloErrorType> subRecordData({
    required HaloDataId dataId,
    bool onlyNotifyKey = false,
  }) async => HaloErrorType.noError;

  /// Accepts the unsubscription without doing anything.
  @override
  Future<HaloErrorType> unSubRecordData({required HaloDataId dataId}) async =>
      HaloErrorType.noError;

  /// Answers a communication error: the fake holds no record.
  @override
  Future<ResultWithRequiredValue<HaloErrorType, HaloRecordPacket>> readRecordData({
    required HaloRecordKey recordKey,
  }) async => const ResultWithRequiredValue(status: HaloErrorType.commError);

  /// Answers a communication error: the fake holds no record.
  @override
  Future<ResultWithRequiredValue<HaloErrorType, List<HaloRecordKey>>> getAllRecordDataKeys({
    required HaloDataId dataId,
  }) async =>
      const ResultWithRequiredValue(status: HaloErrorType.noError, value: <HaloRecordKey>[]);

  /// Accepts the acknowledgement without doing anything.
  @override
  Future<HaloErrorType> ackRecordData({required HaloRecordKey recordKey}) async =>
      HaloErrorType.noError;

  /// Remembers that the component was closed, then closes it.
  @override
  Future<void> disposeLifeCycle() async {
    isClosed = true;

    await super.disposeLifeCycle();
  }
}

/// The requests a device sends to the application.
class FakeRequestFromDeviceHardware extends AbstractHaloRequestFromDeviceHardware {
  /// True once the component has been closed.
  bool isClosed;

  /// Class constructor
  FakeRequestFromDeviceHardware() : isClosed = false;

  /// Remembers that the component was closed, then closes it.
  @override
  Future<void> disposeLifeCycle() async {
    isClosed = true;

    await super.disposeLifeCycle();
  }
}

/// The requests the application sends to a device which answers what the test asks it to.
class FakeRequestToDeviceHardware extends AbstractHaloRequestToDeviceHardware {
  /// The result the device answers a function with.
  HaloRequestResult? functionResult;

  /// The error the device answers a procedure with.
  HaloErrorType procedureError;

  /// The error the device answers an order with.
  HaloErrorType orderError;

  /// The requests which reached the device.
  final List<HaloRequestParamsPacket> calledRequests;

  /// The timeouts the requests reached the device with.
  final List<Duration> executionTimeouts;

  /// True once the component has been closed.
  bool isClosed;

  /// Class constructor
  FakeRequestToDeviceHardware({super.parentLogger})
    : procedureError = HaloErrorType.noError,
      orderError = HaloErrorType.noError,
      calledRequests = [],
      executionTimeouts = [],
      isClosed = false;

  /// Records the request and its timeout, then answers the result the test set, or a successful one
  /// with an empty payload when it set none.
  @override
  Future<HaloRequestResult> implCallFunction({
    required HaloRequestParamsPacket request,
    required Duration executionTimeout,
  }) async {
    calledRequests.add(request);
    executionTimeouts.add(executionTimeout);

    return functionResult ??
        HaloRequestResult(
          requestId: request.requestId,
          status: HaloErrorType.noError,
          value: HaloPayloadPacket(),
        );
  }

  /// Records the request and its timeout, then answers the error the test set for the procedures.
  @override
  Future<HaloErrorType> implCallProcedure({
    required HaloRequestParamsPacket request,
    required Duration executionTimeout,
  }) async {
    calledRequests.add(request);
    executionTimeouts.add(executionTimeout);

    return procedureError;
  }

  /// Records the request, then answers the error the test set for the orders.
  @override
  Future<HaloErrorType> implCallOrder({required HaloRequestParamsPacket request}) async {
    calledRequests.add(request);

    return orderError;
  }

  /// Remembers that the component was closed.
  @override
  Future<void> disposeLifeCycle() async {
    isClosed = true;

    await super.disposeLifeCycle();
  }
}

/// A hardware layer built on the components a test can drive.
class FakeHaloHardware extends AbstractHaloHardware {
  /// The attributes of the device.
  FakeAttributeHardware get fakeAttributes => attributeHardware as FakeAttributeHardware;

  /// The instant data of the device.
  FakeInstantDataHardware get fakeInstantData => instantDataHardware as FakeInstantDataHardware;

  /// The record data of the device.
  FakeRecordDataHardware get fakeRecordData => recordDataHardware as FakeRecordDataHardware;

  /// The requests the device sends to the application.
  FakeRequestFromDeviceHardware get fakeRequestsFromDevice =>
      requestFromDeviceHardware as FakeRequestFromDeviceHardware;

  /// The requests the application sends to the device.
  FakeRequestToDeviceHardware get fakeRequestsToDevice =>
      requestToDeviceHardware as FakeRequestToDeviceHardware;

  /// Class constructor
  FakeHaloHardware()
    : super(
        attributeHardware: FakeAttributeHardware(),
        instantDataHardware: FakeInstantDataHardware(),
        recordDataHardware: FakeRecordDataHardware(),
        requestFromDeviceHardware: FakeRequestFromDeviceHardware(),
        requestToDeviceHardware: FakeRequestToDeviceHardware(),
      );
}
