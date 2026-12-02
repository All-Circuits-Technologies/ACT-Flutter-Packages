// SPDX-FileCopyrightText: 2024 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_ble_manager/act_ble_manager.dart';
import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_flutter_utility/act_flutter_utility.dart';

/// This the state of the `BleConnectToDeviceBloc` bloc
///
/// We could have directly used the [bondState] and [connectionState] from the [device] instead
/// of storing those information in the state, but when the update of those states are fast, the
/// view might loose some information.
/// For instance, when we connect to a device, the device emits a connecting state which fire a new
/// [BleConnectToDeviceState] in the bloc, but while flutter is rebuilding the view the device is
/// now connected. Therefore when we will read the connection state it will be
/// [DeviceConnectionState.connected]. Therefore, you will be loosing the connecting state.
/// We do the choice to display all the states to the view, which can manage by itself thresholds.
class BleConnectToDeviceState extends BlocStateForMixin<BleConnectToDeviceState> {
  /// This is the status of the call to the BLE manager to connect to the device.
  ///
  /// The call is loading when we enter in the BLE device connection process and, once it is
  /// ended, it tells if we have failed to connect (`connectionCall.isError`). This only works if
  /// the user tried to connect to the device through the `ChooseDeviceToConnectToEvent` event.
  final AsyncCallBoolStatus connectionCall;

  /// This is the device we are interacting with.
  /// If not null, the device may have a [connectionState] equals to
  /// [DeviceConnectionState.disconnected]
  /// If null, we are not connected to a device.
  ///
  /// The better way to know if we are connected to a device or not, it's to verify the value of
  /// [connectionState].
  final BleDevice? device;

  /// The current [bondState] of the device. If we aren't connected to a device, this state is
  /// equals to [BondState.unknown]
  final BondState bondState;

  /// The current [connectionState] of the device. If we aren't connected to a device, this state is
  /// equals to [DeviceConnectionState.disconnected]
  final DeviceConnectionState connectionState;

  /// True if we are trying to connect to a new device.
  ///
  /// The connecting value is returned from the BleDevice we are connecting to and it may take some
  /// times to get the value.
  /// The [connectionCall] is loading when we call the connect method.
  /// Therefore to listen the connecting status and loading give us a better feedback on the
  /// connection process
  bool get isLoadingOrConnecting =>
      connectionCall.loading || connectionState == DeviceConnectionState.connecting;

  /// Class constructor
  const BleConnectToDeviceState({
    required this.connectionCall,
    required this.device,
    required this.bondState,
    required this.connectionState,
  }) : super();

  /// Init class constructor
  const BleConnectToDeviceState.init()
    : connectionCall = const AsyncCallStatus.init(),
      device = null,
      bondState = BondState.unknown,
      connectionState = DeviceConnectionState.disconnected,
      super();

  /// {@macro act_flutter_utility.BlocStateForMixin.copyWith}
  @override
  BleConnectToDeviceState copyWith({
    AsyncCallBoolStatus? connectionCall,
    BleDevice? device,
    bool forceDeviceValue = false,
    BondState? bondState,
    DeviceConnectionState? connectionState,
  }) => BleConnectToDeviceState(
    connectionCall: connectionCall ?? this.connectionCall,
    device: device ?? (forceDeviceValue ? null : this.device),
    bondState: bondState ?? this.bondState,
    connectionState: connectionState ?? this.connectionState,
  );

  /// Copy the current state when the user has explicitly asked to connect to the [device]
  ///
  /// We get the [connectionState] and [bondState] values from the device itself.
  /// We also reset the result of the [connectionCall], but we keep its loading value.
  BleConnectToDeviceState copyWithNewDevice({required BleDevice device}) => copyWith(
    connectionCall: connectionCall.copyWith(forceResultValue: true),
    device: device,
    connectionState: device.connectionState,
    bondState: device.bondState,
  );

  /// Copy the current state when we call the connection method
  BleConnectToDeviceState copyWithConnectionLoading() =>
      copyWith(connectionCall: connectionCall.copyWithLoading());

  /// Copy the current state when the connection to the device, asked by the user, is ended
  ///
  /// [result] is [BoolResultStatus.error] if the connection has failed.
  BleConnectToDeviceState copyWithConnectionResult({required BoolResultStatus result}) =>
      copyWith(connectionCall: connectionCall.copyWithResult(result: result));

  /// Copy the current state when the [connectionState] of the device is updated
  BleConnectToDeviceState copyWithConnectionState({
    required DeviceConnectionState connectionState,
  }) => copyWith(connectionState: connectionState);

  /// Copy the current state when the [bondState] of the device is updated
  BleConnectToDeviceState copyWithBondState({required BondState bondState}) =>
      copyWith(bondState: bondState);

  /// Copy the current state when the user asked to disconnect from the currently connected device
  BleConnectToDeviceState copyToDisconnectedState() => copyWith(
    forceDeviceValue: true,
    connectionState: DeviceConnectionState.disconnected,
    bondState: BondState.unknown,
  );

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [
    ...super.props,
    connectionCall,
    device?.id,
    connectionState,
    bondState,
  ];
}
