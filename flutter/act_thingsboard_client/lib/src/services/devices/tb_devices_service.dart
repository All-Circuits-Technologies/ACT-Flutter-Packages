// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_http_client_manager/act_http_client_manager.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_thingsboard_client/src/managers/abs_tb_server_req_manager.dart';
import 'package:act_thingsboard_client/src/services/devices/values/tb_device_values.dart';
import 'package:act_thingsboard_client/src/services/devices/values/tb_telemetry_handler.dart';
import 'package:flutter/foundation.dart';
import 'package:thingsboard_client/thingsboard_client.dart';

/// This service manages the Thingsboard devices
class TbDevicesService extends AbsWithLifeCycle {
  /// The logs category linked to devices
  static const _loggerCategory = "devices";

  /// The default devices number to get by page
  static const _devicesNumberByPage = 50;

  /// The thingsboard request service
  final AbsTbServerReqManager _requestManager;

  /// The logger the service creates its own logger from, null when it has no parent
  final LogsHelper? _parentLogsHelper;

  /// The logs helper linked to the manager
  ///
  /// It is a sub logger of the parent logger given to the constructor, or a logger on its own when
  /// there is no parent logger. It is created in [initLifeCycle].
  late final LogsHelper _logsHelper;

  /// The device values linked to the known devices
  final Map<String, TbDeviceValues> _deviceValues;

  /// Class constructor
  ///
  /// `parentLogsHelper` is the logger the service creates its own logger from, usually the one of
  /// the [AbsTbServerReqManager] which owns it. When it's null, the service logs with a logger
  /// which hasn't any parent.
  TbDevicesService({required this._requestManager, this._parentLogsHelper}) : _deviceValues = {};

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    _logsHelper =
        _parentLogsHelper?.createSubLogger(subCategory: _loggerCategory) ??
        LogsHelper(category: _loggerCategory);
  }

  /// The method creates and returns a [TbTelemetryHandler] linked to the [deviceId] given
  TbTelemetryHandler createTelemetryHandler(String deviceId) {
    var deviceValues = _deviceValues[deviceId];

    if (deviceValues == null) {
      deviceValues = TbDeviceValues(
        requestManager: _requestManager,
        deviceId: deviceId,
        logsHelper: _logsHelper,
      );
      _deviceValues[deviceId] = deviceValues;
    }

    return deviceValues.createTelemetryHandler();
  }

  /// Get the customer id of the current user. This can only work if the current user is linked to
  /// a customer and not a tenant.
  ///
  /// The status is [RequestStatus.ok] and the value is the customer id when it succeeds. Otherwise
  /// the value is null and the status is:
  /// - [RequestStatus.loginError] if nobody is logged;
  /// - [RequestStatus.forbiddenError] if the logged user isn't linked to a customer;
  /// - the status of the failed request if the server could not be reached.
  Future<ResultWithStatus<RequestStatus, String>> getCurrentCustomerId() async {
    final authUserResult = await _requestManager.request(
      (tbClient) async => tbClient.getAuthUser(),
    );
    final authUser = authUserResult.value;

    if (authUserResult.isError) {
      _logsHelper.w("The request of the auth user failed, we can't get the customer id");
      return ResultWithStatus(status: authUserResult.status);
    }

    if (authUser == null) {
      _logsHelper.w("We aren't logged, we can't get the customer id");
      return const ResultWithStatus(status: RequestStatus.loginError);
    }

    final customerId = authUser.customerId;

    if (customerId == null) {
      _logsHelper.w(
        "We aren't logged with a customer user account; therefore we can't get its "
        "customer id",
      );
      return const ResultWithStatus(status: RequestStatus.forbiddenError);
    }

    return ResultWithStatus(status: RequestStatus.ok, value: customerId);
  }

  /// Get the devices linked to the current user, the user has to be a customer user
  ///
  /// The status is [RequestStatus.ok] and the value is the page of devices when it succeeds.
  /// Otherwise the value is null and the status is the one of the failure, see
  /// [getCurrentCustomerId] for the cases of the customer id, or the status of the failed request
  /// of the devices.
  Future<ResultWithStatus<RequestStatus, PageData<Device>>> getCurrentCustomerDevices({
    PageLink? pageLink,
  }) async {
    final customerIdResult = await getCurrentCustomerId();
    final customerId = customerIdResult.value;

    if (customerIdResult.isError || customerId == null) {
      _logsHelper.w(
        "There is a problem with user customer id; we can't get the current customer "
        "devices",
      );
      return ResultWithStatus(status: customerIdResult.status);
    }

    final result = await _requestManager.request(
      (tbClient) async => tbClient.getDeviceService().getCustomerDevices(
        customerId,
        pageLink ?? PageLink(_devicesNumberByPage),
      ),
    );

    if (result.isError) {
      _logsHelper.w(
        "A problem occurred when tried to request the customer devices from the "
        "server",
      );
    }

    return result;
  }

  /// Get the devices of the current user, with the information the server adds to them, the user
  /// has to be a customer user.
  ///
  /// A [DeviceInfo] carries what a [Device] does not: whether the device is active, the title of
  /// the customer it belongs to and the name of its profile.
  ///
  /// The status is [RequestStatus.ok] and the value is the page of device infos when it succeeds.
  /// Otherwise the value is null and the status is the one of the failure, see
  /// [getCurrentCustomerId] for the cases of the customer id, or the status of the failed request
  /// of the device infos.
  Future<ResultWithStatus<RequestStatus, PageData<DeviceInfo>>> getCurrentCustomerDeviceInfos({
    PageLink? pageLink,
  }) async {
    final customerIdResult = await getCurrentCustomerId();
    final customerId = customerIdResult.value;

    if (customerIdResult.isError || customerId == null) {
      _logsHelper.w(
        "There is a problem with user customer id; we can't get the current customer "
        "device infos",
      );
      return ResultWithStatus(status: customerIdResult.status);
    }

    final result = await _requestManager.request(
      (tbClient) async => tbClient.getDeviceService().getCustomerDeviceInfos(
        customerId,
        pageLink ?? PageLink(_devicesNumberByPage),
      ),
    );

    if (result.isError) {
      _logsHelper.w(
        "A problem occurred when tried to request the customer device infos from the "
        "server",
      );
    }

    return result;
  }

  /// Get a device by its name, the device has to be attached to the customer of the current user.
  ///
  /// The current user has to be linked to a customer.
  ///
  /// The status is an error if a problem occurred in the process. Otherwise the status is a
  /// success, and the value is the device retrieved, or null if the device is unknown for the
  /// current user.
  Future<ResultWithBoolStatus<DeviceInfo>> getCustomerDeviceByName({
    required String deviceName,
  }) async {
    final customerIdResult = await getCurrentCustomerId();
    final customerId = customerIdResult.value;

    if (customerIdResult.isError || customerId == null) {
      _logsHelper.w("There is a problem with user customer id; we can't get the device by name");
      return const ResultWithBoolStatus(status: BoolResultStatus.error);
    }

    var pageLink = PageLink(_devicesNumberByPage, 0, deviceName);
    DeviceInfo? deviceFound;
    var hasNext = true;

    while (deviceFound == null && hasNext) {
      final result = await _requestManager.request(
        (tbClient) async =>
            tbClient.getDeviceService().getCustomerDeviceInfos(customerId, pageLink),
      );

      final pageData = result.value;

      if (result.isError || pageData == null) {
        _logsHelper.w(
          "A problem occurred when tried to request the customer devices from the "
          "server",
        );
        return const ResultWithBoolStatus(status: BoolResultStatus.error);
      }

      for (final device in pageData.data) {
        if (device.name == deviceName) {
          deviceFound = device;
        }
      }

      hasNext = pageData.hasNext;

      if (hasNext) {
        pageLink = PageLink(_devicesNumberByPage, pageLink.page + 1, deviceName);
      }
    }

    return ResultWithBoolStatus(status: BoolResultStatus.success, value: deviceFound);
  }

  /// Forget the values of every device watched so far: their subscriptions are given up, and the
  /// next handler asked for a device starts from nothing. The request manager calls it when the
  /// user leaves, so that nothing of an account reaches the next one.
  @mustCallSuper
  Future<void> clear() async {
    for (final watcher in _deviceValues.values) {
      await watcher.disposeLifeCycle();
    }

    _deviceValues.clear();
  }

  /// Dispose the service
  @override
  Future<void> disposeLifeCycle() async {
    await clear();

    await super.disposeLifeCycle();
  }
}
