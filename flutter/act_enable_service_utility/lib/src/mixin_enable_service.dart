// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_app_life_cycle_manager/act_app_life_cycle_manager.dart';
import 'package:act_contextual_views_manager/act_contextual_views_manager.dart';
import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_dart_value_keeper/act_dart_value_keeper.dart';
import 'package:act_enable_service_utility/src/enable_service_element.dart';
import 'package:act_enable_service_utility/src/enable_service_view_context.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:app_settings/app_settings.dart';
import 'package:flutter/widgets.dart';

/// This mixin contains the management of service activation for Managers
mixin MEnableService on AbsWithLifeCycle {
  /// This is the timeout to wait for the service status after having open the phone settings
  static const defaultWaitForStatusAfterOpenSetting = Duration(seconds: 5);

  /// The logger category linked to the static methods, used when the caller gives no logger
  static const _loggerCategory = "enableService";

  /// The activation status, and the stream of its changes
  final _enabledKeeper = ValueKeeperWithStream<bool>(value: false);

  /// Say if the service is enabled or not
  bool get isEnabled => _enabledKeeper.value;

  /// The stream of the service state
  Stream<bool> get enabledStream => _enabledKeeper.valueStream;

  /// Check and ask for service activation, if [askToUser] is equals to true, the method calls
  /// [askForEnabling] method otherwise it tests the current service status.
  ///
  /// If [displayContextualIfNeeded] is equals to true and if the service is not enabled, the method
  /// will ask to display a HMI to inform the user of the necessity to enable the service. If false,
  /// no HMI displayed is and we redirect the user to the system activation page.
  ///
  /// If [isAcceptanceCompulsory] and if [displayContextualIfNeeded] are both equals to true, the
  /// displayed HMI will stay up as long as the service is disabled
  Future<bool> checkAndAskForEnabling({
    bool askToUser = true,
    bool displayContextualIfNeeded = true,
    bool isAcceptanceCompulsory = false,
  }) async {
    if (!askToUser) {
      return isEnabled;
    }

    return askForEnabling(
      isAcceptanceCompulsory: isAcceptanceCompulsory,
      displayContextualIfNeeded: displayContextualIfNeeded,
    );
  }

  /// To call in order to update the service state
  /// We use a method instead of a setter because we may want to override the method.
  @protected
  // The method is used like a setter (which we do not want, see above); therefore the parameter
  // can be positional
  // ignore: avoid_positional_boolean_parameters, use_setters_to_change_properties
  void setEnabled(bool isEnabled) {
    _enabledKeeper.value = isEnabled;
  }

  /// {@template act_enable_service_utility.MEnableService.askForEnabling}
  /// This is called when we want to activate the service linked to the manager
  /// The manager has to override this method in order to do particular things linked to its process
  /// The method has to return true if the service is enabled at the process end
  ///
  /// If [displayContextualIfNeeded] is equals to true and if the service is not enabled, the method
  /// will ask to display a HMI to inform the user of the necessity to enable the service. If false,
  /// no HMI displayed is and we redirect the user to the system activation page.
  ///
  /// If [isAcceptanceCompulsory] and if [displayContextualIfNeeded] are both equals to true, the
  /// displayed HMI will stay up as long as the service is disabled
  /// {@endtemplate}
  @protected
  Future<bool> askForEnabling({
    bool isAcceptanceCompulsory = false,
    bool displayContextualIfNeeded = true,
  });

  /// This may be called to display a dialog before asking for an user action (in order to enable)
  /// the service
  ///
  /// To override the default context to call another one, use the [overrideContext] parameter
  ///
  /// If [displayContextualIfNeeded] is equals to true, the method will display a HMI to inform the
  /// user of the necessity to enable the service. If false, no HMI is displayed and we return with
  /// the [ViewDisplayStatus.ok] status.
  ///
  /// If [isAcceptanceCompulsory] and if [displayContextualIfNeeded] are both equals to true, the
  /// displayed HMI will stay up as long as the service is disabled
  ///
  /// Add in [manageEnabling], all the service enable asking: the opening of system page and waiting
  /// for the result.
  /// The status of its `ResultWithBoolStatus` tells whether the enabling succeeded, and its value
  /// is given as the custom result of the [ViewDisplayResult].
  @protected
  Future<ViewDisplayResult<C>> requestUser<C>({
    EnableServiceViewContext? overrideContext,
    bool isAcceptanceCompulsory = false,
    bool displayContextualIfNeeded = true,
    DoActionDisplayCallback<C>? manageEnabling,
  }) async {
    if (!displayContextualIfNeeded) {
      if (manageEnabling == null) {
        return const ViewDisplayResult(status: ViewDisplayStatus.ok);
      }

      final result = await manageEnabling();

      return ViewDisplayResult(
        status: result.isSuccess ? ViewDisplayStatus.ok : ViewDisplayStatus.error,
        customResult: result.value,
      );
    }

    return globalGetIt().get<ContextualViewsManager>().display(
      context:
          overrideContext ??
          EnableServiceViewContext(
            element: getElement(),
            isAcceptanceCompulsory: isAcceptanceCompulsory,
          ),
      doAction: manageEnabling,
    );
  }

  /// {@template act_enable_service_utility.MEnableService.getElement}
  /// Get the element linked to this service
  /// {@endtemplate}
  @protected
  EnableServiceElement getElement();

  /// Opens the application wanted setting [settingsType] and wait for the status to be updated
  ///
  /// This is useful when the service status may take time to be updated after the return to the
  /// application.
  ///
  /// This method waits the app to recognise that we return to the app and then the value has been
  /// updated.
  /// If the value hasn't been updated by the user we wait the [timeout]
  ///
  /// If the settings can't be opened, the error is logged with [logger] (or with a logger of the
  /// mixin when it's null) and the method waits for the [timeout] all the same.
  ///
  /// See the method [WaitUtility.waitForStatus] for the parameters details.
  @protected
  static Future<T> openAppSettingAndWaitForUpdate<T>({
    required FutureOr<bool> Function(T status) isExpectedStatus,
    required FutureOr<T> Function() valueGetter,
    required Stream<T> statusEmitter,
    required AppSettingsType settingsType,
    Duration timeout = defaultWaitForStatusAfterOpenSetting,
    MixinActLogger? logger,
  }) async => WaitUtility.waitForStatus<T>(
    isExpectedStatus: isExpectedStatus,
    valueGetter: valueGetter,
    statusEmitter: statusEmitter,
    doAction: () async {
      await globalGetIt().get<AppLifeCycleManager>().waitForegroundApp(
        leaveTheApp: () async {
          var isOpened = true;
          try {
            await AppSettings.openAppSettings(type: settingsType);
          } catch (error) {
            _resolveLogger(logger).e("Failed to open the app settings $settingsType: $error");
            isOpened = false;
          }

          return isOpened;
        },
      );
      return true;
    },
    timeout: timeout,
    logger: _resolveLogger(logger),
  );

  /// Get the logger to log with: the one given by the caller, or a logger of the mixin
  static MixinActLogger _resolveLogger(MixinActLogger? logger) =>
      logger ?? LogsHelper(category: _loggerCategory);

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  @override
  Future<void> disposeLifeCycle() async {
    await _enabledKeeper.disposeLifeCycle();
    await super.disposeLifeCycle();
  }
}
