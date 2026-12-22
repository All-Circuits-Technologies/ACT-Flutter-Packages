// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_abs_peripherals_manager/act_abs_peripherals_manager.dart';
import 'package:act_ble_manager/src/gap/ble_gap_service.dart';
import 'package:act_ble_manager/src/gatt/ble_gatt_service.dart';
import 'package:act_ble_manager/src/mixins/mixin_ble_conf.dart';
import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_enable_service_utility/act_enable_service_utility.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_permissions_manager/act_permissions_manager.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';

/// Builder for creating the BleManager
class BleBuilder<C extends MixinBleConf> extends AbstractPeriphBuilder<BleManager> {
  /// A factory to create a manager instance
  BleBuilder() : super(() => BleManager(confGetter: globalGetIt().get<C>));

  /// List of manager dependence
  @override
  Iterable<Type> dependsOn() => [LoggerManager, C, ...super.dependsOn()];
}

/// This class manages everything related to Bluetooth Low energy
class BleManager extends AbstractPeriphManager {
  /// This timeout is used when we are enabling the BLE
  static const _enableTimeout = Duration(seconds: 10);

  /// This is the logs category to use for the BLE manager and its dependencies
  static const _loggerCategory = "ble";

  /// {@template act_ble_manager.BleManager.bleGattService}
  /// This is the service which manages everything linked to the GATT service
  /// {@endtemplate}
  late final BleGattService bleGattService;

  /// This is the service which manages everything linked to the GAP service
  late final BleGapService bleGapService;

  /// The logs helper linked to the BLE manager
  ///
  /// It is created by the constructor, because the manager may log before it is initialized (the
  /// BLE lib status is listened as soon as the manager is built). The services of the manager and
  /// the devices log with sub loggers of this logger.
  final LogsHelper logsHelper;

  /// This is the flutter ble instance
  final FlutterReactiveBle _flutterBle;

  /// This is the getter for the BLE configuration
  final MixinBleConf Function() _confGetter;

  /// This is the controller of the BLE re-init stream
  final StreamController<void> _bleReInitCtrl;

  /// This is the subscription for the BLE status
  StreamSubscription<BleStatus>? _bleStatusSub;

  /// This allows to receive an event when the BLE lib is reinitialized
  Stream<void> get libReInitStream => _bleReInitCtrl.stream;

  /// [BleManager] constructor
  BleManager({required this._confGetter})
    : logsHelper = LogsHelper(category: _loggerCategory),
      _flutterBle = FlutterReactiveBle(),
      _bleReInitCtrl = StreamController<void>.broadcast() {
    bleGapService = BleGapService(bleManager: this, flutterReactiveBle: _flutterBle);
    bleGattService = BleGattService(bleManager: this, flutterReactiveBle: _flutterBle);
    _bleStatusSub = _flutterBle.statusStream.listen(
      _onBleStatusUpdated,
      onError: _onBleStatusError,
    );
    _onBleStatusUpdated(_flutterBle.status);
  }

  /// Init manager
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();

    await bleGapService.initLifeCycle();

    // We get the "display scanned device in logs" information from env manager and set it to the
    // GAP service
    bleGapService.displayScannedDeviceInLogs = _confGetter().displayScannedDeviceInLogs.load();

    await bleGattService.initLifeCycle();
  }

  /// Manage the enabling of BLE
  ///
  /// If [displayContextualIfNeeded] is equals to true and if the service is not enabled, the method
  /// will ask to display a HMI to inform the user of the necessity to enable the service. If false,
  /// no HMI displayed is and we redirect the user to the system activation page.
  ///
  /// If [isAcceptanceCompulsory] and if [displayContextualIfNeeded] are both equals to true, the
  /// displayed HMI will stay up as long as the service is disabled
  @override
  Future<bool> askForEnabling({
    bool isAcceptanceCompulsory = false,
    bool displayContextualIfNeeded = true,
  }) async {
    if (isEnabled || _flutterBle.status == BleStatus.ready) {
      // Nothing to do more
      // We set to true, in case the status hasn't been received correctly
      setEnabled(true);
      return true;
    }

    // We wait to receive a BLE status ready
    final tmpStatus = await _manageServiceEnabling(
      isAcceptanceCompulsory: isAcceptanceCompulsory,
      displayContextualIfNeeded: displayContextualIfNeeded,
    );

    setEnabled(tmpStatus == BleStatus.ready);

    return isEnabled;
  }

  /// Override the default [checkAndAskPermissions] to wait for the BLE status update before
  /// returning
  @override
  Future<bool> checkAndAskPermissions({
    bool displayContextualIfNeeded = true,
    bool isAcceptanceCompulsory = false,
  }) async {
    if (!(await super.checkAndAskPermissions(
      displayContextualIfNeeded: displayContextualIfNeeded,
      isAcceptanceCompulsory: isAcceptanceCompulsory,
    ))) {
      return false;
    }

    // We wait to receive a BLE status different of unauthorized before continue
    await _waitForStatus(isExpectedStatus: (status) => status != BleStatus.unauthorized);

    return true;
  }

  /// Get the service element type
  @override
  EnableServiceElement getElement() => EnableServiceElement.ble;

  /// Get the config linked to the permissions
  @override
  List<PermissionConfig> getPermissionsConfig() => [
    const PermissionConfig(element: PermissionElement.ble),
  ];

  /// This method allows to reinitialize the Flutter BLE lib
  ///
  /// If a scan was processing, it will restart it
  ///
  /// Returns true if the lib has been reinitialized, false if the reinitialization failed
  Future<bool> reInitFlutterBle() async {
    var hasFailed = false;
    try {
      await _flutterBle.deinitialize();
      await _flutterBle.initialize();
    } catch (error) {
      logsHelper.e('We failed to reinitialize the flutter BLE lib: $error');
      hasFailed = true;
    }

    if (hasFailed) {
      return false;
    }

    logsHelper.d('Reinitialize the flutter BLE lib');

    _bleReInitCtrl.add(null);

    await _onBleReInit();

    return true;
  }

  /// Manage the service enabling by asking the user to do the right thing
  ///
  /// This method is reentrant if multiple services enabling has to be asked to user
  ///
  /// If [displayContextualIfNeeded] is equals to true and if the service is not enabled, the method
  /// will ask to display a HMI to inform the user of the necessity to enable the service. If false,
  /// no HMI displayed is and we redirect the user to the system activation page.
  ///
  /// If [isAcceptanceCompulsory] and if [displayContextualIfNeeded] are both equals to true, the
  /// displayed HMI will stay up as long as the service is disabled
  Future<BleStatus> _manageServiceEnabling({
    bool isAcceptanceCompulsory = false,
    bool displayContextualIfNeeded = true,
  }) async {
    final bleStatus = _flutterBle.status;

    if (bleStatus == BleStatus.unauthorized) {
      logsHelper.w("Permissions are not granted for BLE, we can't enable it");
      return bleStatus;
    }

    if (bleStatus == BleStatus.unsupported) {
      logsHelper.w("There is no bluetooth on this device");
      return bleStatus;
    }

    AppSettingsType settingsType;
    EnableServiceViewContext? viewContext;

    if (bleStatus == BleStatus.locationServicesDisabled) {
      viewContext = EnableServiceViewContext(
        element: EnableServiceElement.bleLocation,
        isAcceptanceCompulsory: isAcceptanceCompulsory,
      );

      settingsType = AppSettingsType.location;
    } else {
      // In that case, we use the default view context
      settingsType = AppSettingsType.bluetooth;
    }

    // We request the user to ask him to enable the BLE service
    final dialogResult = await requestUser<BleStatus>(
      isAcceptanceCompulsory: isAcceptanceCompulsory,
      displayContextualIfNeeded: displayContextualIfNeeded,
      overrideContext: viewContext,
      manageEnabling: () async {
        // We wait to receive a BLE status ready
        var tmpStatus = await _openAppSettingAndWaitForBleStatus(
          settingsType: settingsType,
          isExpectedStatus: (status) => status == BleStatus.ready,
        );

        if (bleStatus != tmpStatus &&
            (tmpStatus == BleStatus.locationServicesDisabled ||
                tmpStatus == BleStatus.poweredOff)) {
          // We do this in case where both location and BLE services are disabled
          /* TODO(brolandeau): I haven't tested this case, I'm not sure it's doing what we expect
                                 (open a new contextual view for the other service)
             */
          tmpStatus = await _manageServiceEnabling(
            isAcceptanceCompulsory: isAcceptanceCompulsory,
            displayContextualIfNeeded: displayContextualIfNeeded,
          );
        }

        return ResultWithBoolStatus(
          status: BoolResultStatus.convertBoolReturn(tmpStatus == BleStatus.ready),
          value: tmpStatus,
        );
      },
    );

    if (!dialogResult.status.isPositiveResult) {
      // In that case the user has refused, we get the current status
      return _flutterBle.status;
    }

    if (dialogResult.customResult == null) {
      assert(
        false,
        "The view used to request the user hasn't returned the service status as "
        "expected, it's a problem of development",
      );
      logsHelper.w("The view used to request the user hasn't returned the permission status");
      return _flutterBle.status;
    }

    return dialogResult.customResult!;
  }

  /// Useful method to wait for a particular flutter BLE status after doing some action on the
  /// permissions or BLE service state
  ///
  /// Because the BLE service activation or permissions update may take some time to be acknowledged
  /// by the lib, they advise to listen the statusStream property in [_flutterBle] and waits for
  /// events to have the right status after an action.
  Future<BleStatus> _waitForStatus({required bool Function(BleStatus) isExpectedStatus}) =>
      WaitUtility.waitForStatus(
        isExpectedStatus: isExpectedStatus,
        statusEmitter: _flutterBle.statusStream,
        valueGetter: () => _flutterBle.status,
        timeout: _enableTimeout,
        logger: logsHelper,
      );

  /// This method is useful to open an app setting and wait for the ble status update before
  /// returning
  Future<BleStatus> _openAppSettingAndWaitForBleStatus({
    required bool Function(BleStatus) isExpectedStatus,
    required AppSettingsType settingsType,
  }) => MEnableService.openAppSettingAndWaitForUpdate<BleStatus>(
    isExpectedStatus: isExpectedStatus,
    settingsType: settingsType,
    statusEmitter: _flutterBle.statusStream,
    valueGetter: () => _flutterBle.status,
    timeout: _enableTimeout,
    logger: logsHelper,
  );

  /// Called when the BLE status is updated
  void _onBleStatusUpdated(BleStatus status) {
    setEnabled(status == BleStatus.ready);
  }

  /// Called when an error occurred in the stream of the BLE lib status
  void _onBleStatusError(Object error) {
    logsHelper.e('An error occurred in the BLE status stream: $error');
  }

  /// Called when the BLE is reinitialized to listen the status stream
  Future<void> _onBleReInit() async {
    await _bleStatusSub?.cancel();
    _bleStatusSub = _flutterBle.statusStream.listen(
      _onBleStatusUpdated,
      onError: _onBleStatusError,
    );
    _onBleStatusUpdated(_flutterBle.status);
  }

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  @override
  Future<void> disposeLifeCycle() async {
    final futuresList = <Future>[
      bleGapService.disposeLifeCycle(),
      bleGattService.disposeLifeCycle(),
      _bleReInitCtrl.close(),
    ];

    if (_bleStatusSub != null) {
      futuresList.add(_bleStatusSub!.cancel());
    }

    await Future.wait(futuresList);

    return super.disposeLifeCycle();
  }
}
