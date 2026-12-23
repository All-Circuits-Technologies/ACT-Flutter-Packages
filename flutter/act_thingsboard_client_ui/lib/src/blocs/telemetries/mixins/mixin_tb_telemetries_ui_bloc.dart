// SPDX-FileCopyrightText: 2023, 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_internet_connectivity_manager/act_internet_connectivity_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_thingsboard_client/act_thingsboard_client.dart';
import 'package:act_thingsboard_client_ui/act_thingsboard_client_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// This callback is used to get the information of a thingsboard device
///
/// The status of the result tells if a problem occurred in the process or not, and its value is a
/// nullable [DeviceInfo].
///
/// When we succeed to contact Thingsboard but the device is not known, the method will return a
/// success with a null value.
typedef GetDeviceInfo = Future<ResultWithBoolStatus<DeviceInfo>> Function();

/// This mixin is helpful to use the [TbTelemetriesUiBloc] and its states without extending it
mixin MixinTbTelemetriesUiBloc<
  Tb extends AbsTbServerReqManager,
  S extends MixinTbTelemetriesUiState<S>
>
    on BlocForMixin<S>, MixinAsyncInitBloc<S> {
  /// The telemetry handler
  TbTelemetryHandler? _tbTelemetryHandler;

  /// The subscription linked to the time series stream
  StreamSubscription? _timeSeriesSub;

  /// The subscription linked to the attributes stream
  StreamSubscription? _attributesSub;

  /// The subscription linked to the internet connectivity stream
  StreamSubscription? _internetSub;

  /// {@template act_thingsboard_client_ui.MixinTbTelemetriesUiBloc.clientAttributesKeys}
  /// The keys of client attributes to listen
  /// {@endtemplate}
  List<MixinTelemetriesKeys> get clientAttributesKeys => const [];

  /// {@template act_thingsboard_client_ui.MixinTbTelemetriesUiBloc.sharedAttributesKeys}
  /// The keys of shared attributes to listen
  /// {@endtemplate}
  List<MixinTelemetriesKeys> get sharedAttributesKeys => const [];

  /// {@template act_thingsboard_client_ui.MixinTbTelemetriesUiBloc.serverAttributesKeys}
  /// The keys of server attributes to listen
  /// {@endtemplate}
  List<MixinTelemetriesKeys> get serverAttributesKeys => const [];

  /// {@template act_thingsboard_client_ui.MixinTbTelemetriesUiBloc.timeSeriesKeys}
  /// The keys of time series attributes to listen
  /// {@endtemplate}
  List<MixinTelemetriesKeys> get timeSeriesKeys => const [];

  /// {@template act_thingsboard_client_ui.MixinTbTelemetriesUiBloc.getDeviceInfo}
  /// This method is used to get the information of the device we want to listen telemetries from
  /// {@endtemplate}
  GetDeviceInfo get getDeviceInfo;

  /// {@template act_thingsboard_client_ui.MixinTbTelemetriesUiBloc.logsHelper}
  /// The logger of the BLoC, the mixin logs with it.
  ///
  /// The class which uses the mixin provides it.
  /// {@endtemplate}
  @protected
  LogsHelper get logsHelper;

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();

    on<NewTbTimeSeriesValuesUiEvent>(onNewTsValuesEvent);
    on<NewTbAttributesValuesUiEvent>(onNewAttributesValuesEvent);
  }

  /// {@macro act_flutter_utility.MixinAsyncInitBloc.initAsyncBloc}
  @override
  Future<void> initAsyncBloc({required Emitter<S> emit}) async {
    await super.initAsyncBloc(emit: emit);

    DeviceInfo? deviceInfo;

    if (_tbTelemetryHandler == null) {
      deviceInfo = await _initTelemetryHandler(emit);

      if (deviceInfo == null) {
        // A problem occurred, we can't continue
        return;
      }
    }

    if (_tbTelemetryHandler!.areWeListeningTelemetries) {
      // Nothing has to be done
      return;
    }

    final areKeysAdded = await _tbTelemetryHandler!.addKeys(
      tsKeys: timeSeriesKeys,
      sharedKeys: sharedAttributesKeys,
      serverKeys: serverAttributesKeys,
      clientKeys: clientAttributesKeys,
    );
    if (!areKeysAdded) {
      logsHelper.w("Can't subscribe to listen some time series and client attributes");
      emit.call(state.copyWithErrorUiState(genericError: TbTelemetriesUiError.serverError));
      return;
    }

    final currentTsValues = _tbTelemetryHandler!.getTsValues();
    final currentAttrValues = _tbTelemetryHandler!.getAttributeValues();

    /// Call the loading Ui State with telemetries and attributes values
    emit.call(
      state.copyWithTelemetryInit(
        device: deviceInfo,
        tsValues: currentTsValues,
        attributesValues: currentAttrValues,
      ),
    );
  }

  /// {@template act_thingsboard_client_ui.MixinTbTelemetriesUiBloc.onNewTsValuesEvent}
  /// Called when a [NewTbTimeSeriesValuesUiEvent] event is emitted
  /// {@endtemplate}
  @protected
  Future<void> onNewTsValuesEvent(NewTbTimeSeriesValuesUiEvent event, Emitter<S> emitter) async {
    emitter.call(state.copyWithNewTsValues(tsValues: event.tsValues));
  }

  /// {@template act_thingsboard_client_ui.MixinTbTelemetriesUiBloc.onNewAttributesValuesEvent}
  /// Called when a [NewTbAttributesValuesUiEvent] event is emitted
  /// {@endtemplate}
  @protected
  Future<void> onNewAttributesValuesEvent(
    NewTbAttributesValuesUiEvent event,
    Emitter<S> emitter,
  ) async {
    emitter.call(state.copyWithNewAttributesValues(attributesValues: event.attributesValues));
  }

  /// Called to init the [TbTelemetryHandler] linked to this BLoC
  Future<DeviceInfo?> _initTelemetryHandler(Emitter<S> emitter) async {
    final isInternetConnected = await _manageInternetConnectivity();
    if (!isInternetConnected) {
      logsHelper.w(
        "We can't init the telemetry subscription: the phone isn't connected to "
        "internet",
      );
      emitter.call(
        state.copyWithErrorUiState(genericError: TbTelemetriesUiError.noInternetAtStart),
      );
      return null;
    }

    final tbDevicesService = globalGetIt().get<Tb>().devicesService;

    final result = await getDeviceInfo();

    if (result.isError) {
      logsHelper.w(
        "A problem occurred when tried to get the info of the thingsboard device, when "
        "getting to try to get its telemetries",
      );
      emitter.call(state.copyWithErrorUiState(genericError: TbTelemetriesUiError.serverError));
      return null;
    }

    final deviceInfo = result.value;
    if (deviceInfo == null) {
      logsHelper.w(
        "The wanted device info hasn't been found in thingsboard, when getting to try "
        "to get its telemetries",
      );
      emitter.call(state.copyWithErrorUiState(genericError: TbTelemetriesUiError.unknownDevice));
      return null;
    }

    final deviceId = deviceInfo.id?.id;

    if (deviceId == null) {
      logsHelper.e(
        "A problem occurred when tried to get the device id of the thingsboard device, "
        "when getting to try to get its telemetries",
      );
      emitter.call(state.copyWithErrorUiState(genericError: TbTelemetriesUiError.serverError));
      return null;
    }

    final handler = tbDevicesService.createTelemetryHandler(deviceId);
    _tbTelemetryHandler = handler;
    _timeSeriesSub = handler.timeSeriesStream.listen(_onTimeSeriesUpdate);
    _attributesSub = handler.attributesStream.listen(_onAttributesUpdate);

    return deviceInfo;
  }

  /// This manages the internet connectivity in the [_initTelemetryHandler] method
  Future<bool> _manageInternetConnectivity() async {
    final internetManager = globalGetIt().get<InternetConnectivityManager>();

    if (internetManager.hasConnection) {
      // Nothing has to be done
      return true;
    }

    _internetSub ??= internetManager.hasInternetStream.listen(_onInternetUpdate);

    await _onInternetUpdate(internetManager.hasConnection);
    return false;
  }

  /// Called when the internet connection has been updated
  Future<void> _onInternetUpdate(bool hasConnection) async {
    if (!hasConnection) {
      // Nothing has to be done for now
      return;
    }

    await _internetSub?.cancel();
    _internetSub = null;
    add(const AsyncInitEvent());
  }

  /// Called when the time series values are updated
  void _onTimeSeriesUpdate(Map<String, TbTsValue> values) {
    add(NewTbTimeSeriesValuesUiEvent(tsValues: values));
  }

  /// Called when the attribute values are updated
  void _onAttributesUpdate(Map<String, TbExtAttributeData> values) {
    add(NewTbAttributesValuesUiEvent(attributesValues: values));
  }

  /// Get the [GetDeviceInfo] callback from the the given [deviceName]
  static GetDeviceInfo getCallbackFromDeviceName<Tb extends AbsTbServerReqManager>({
    required String deviceName,
  }) =>
      () async =>
          globalGetIt().get<Tb>().devicesService.getCustomerDeviceByName(deviceName: deviceName);

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  @override
  Future<void> disposeLifeCycle() async {
    final futures = <Future>[
      if (_timeSeriesSub != null) _timeSeriesSub!.cancel(),
      if (_attributesSub != null) _attributesSub!.cancel(),
      if (_internetSub != null) _internetSub!.cancel(),
      if (_tbTelemetryHandler != null) _tbTelemetryHandler!.disposeLifeCycle(),
    ];

    await Future.wait(futures);

    await super.disposeLifeCycle();
  }
}
