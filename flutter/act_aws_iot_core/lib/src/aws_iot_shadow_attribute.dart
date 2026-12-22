// SPDX-FileCopyrightText: 2024 Théo Magne <theo.magne@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_aws_iot_core/src/aws_iot_named_shadow.dart';
import 'package:act_dart_value_keeper/act_dart_value_keeper.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:mutex/mutex.dart';

/// This class is used to track an attribute of a shadow
class AwsIotShadowAttribute<T> with MixinWithLifeCycleDispose {
  /// The logger category linked to the attribute, a sub category of the one of its parent logger
  static const _loggerCategory = "attribute";

  /// This is the named of the attribute
  final String _attributeName;

  /// The desired value of the attribute, null until it is known, and the stream of its changes
  final ValueKeeperWithStreamAndNullInit<T> _desiredKeeper;

  /// The reported value of the attribute, null until it is known, and the stream of its changes
  final ValueKeeperWithStreamAndNullInit<T> _reportedKeeper;

  /// This is the shadow used by the attribute
  final AwsIotNamedShadow _shadow;

  /// This is the logger of the attribute
  ///
  /// It is a sub logger of the parent logger given to the constructor, or a logger on its own when
  /// there is no parent logger.
  final MixinActLogger _logger;

  /// This is the mutex that protects the desired value
  final Mutex _desiredValueMutex;

  /// This is the mutex that protects the reported value
  final Mutex _reportedValueMutex;

  /// Subscription to the desired state of the shadow we are tracking
  final List<StreamSubscription> _streamSubscriptions;

  /// This is true if the attribute is writable
  final bool _writable;

  /// This is the function used to get the value of the attribute from the dynamic json value
  // We use the dynamic type here because we store the data as dynamic and cast its value to what we
  // expect to have.
  // ignore: avoid_annotating_with_dynamic
  final T? Function(dynamic jsonValue) _castValue;

  /// Stream for the desired value
  Stream<T> get desiredStream => _desiredKeeper.valueStream;

  /// Stream for the reported value
  Stream<T> get reportedStream => _reportedKeeper.valueStream;

  /// Get the desired value of the attribute
  T? get desiredValue => _desiredKeeper.value;

  /// Get the reported value of the attribute
  T? get reportedValue => _reportedKeeper.value;

  /// Class constructor.
  /// [castValue] can be set to specify how to cast the value from the json value to the attribute
  /// type. If not set, the default cast function will be used (which can handle primitive types).
  ///
  /// [parentLogger] is the logger the attribute creates its own logger from. When it's null, the
  /// attribute logs with a logger which hasn't any parent.
  AwsIotShadowAttribute({
    required this._attributeName,
    required AwsIotNamedShadow shadow,
    // We use the dynamic type here because we store the data as dynamic and cast its value to what
    // we expect to have.
    // ignore: avoid_annotating_with_dynamic
    T? Function(dynamic jsonValue)? castValue,
    this._writable = true,
    MixinActLogger? parentLogger,
  }) : _shadow = shadow,
       _logger =
           parentLogger?.createAbsSubLogger(subCategory: _loggerCategory) ??
           LogsHelper(category: _loggerCategory),
       _castValue = castValue ?? _castPrimitiveType<T>,
       _desiredKeeper = ValueKeeperWithStreamAndNullInit<T>(value: null),
       _reportedKeeper = ValueKeeperWithStreamAndNullInit<T>(value: null),
       _streamSubscriptions = [],
       _desiredValueMutex = Mutex(),
       _reportedValueMutex = Mutex() {
    // Listen to the desired and reported state of the shadow
    _streamSubscriptions.addAll([
      shadow.desiredStateStream.listen(_onDesiredState),
      shadow.reportedStateStream.listen(_onReportedState),
    ]);

    // Get the initial values
    unawaited(_onDesiredState(shadow.desiredState));
    unawaited(_onReportedState(shadow.reportedState));
  }

  /// Change the desired value of the attribute
  Future<bool> setDesired(T newValue) async {
    if (!_writable) {
      _logger.e('Attribute $_attributeName is not writable');
      return false;
    }

    return _shadow.requestUpdate({_attributeName: newValue});
  }

  /// This method is called when the desired state of the shadow changes. It will update the
  /// desired value if the desired value of the attribute has changed
  Future<void> _onDesiredState(Map<String, dynamic> desiredState) =>
      _desiredValueMutex.protect(() async {
        final newDesiredValue = _castValue(desiredState[_attributeName]);

        if (newDesiredValue == null) {
          // The shadow doesn't tell the desired value, we keep the one we know
          return;
        }

        _desiredKeeper.value = newDesiredValue;
      });

  /// This method is called when the reported state of the shadow changes. It will update the
  /// reported value if the reported value of the attribute has changed
  Future<void> _onReportedState(Map<String, dynamic> reportedState) =>
      _reportedValueMutex.protect(() async {
        final newReportedValue = _castValue(reportedState[_attributeName]);

        if (newReportedValue == null) {
          // The shadow doesn't tell the reported value, we keep the one we know
          return;
        }

        _reportedKeeper.value = newReportedValue;
      });

  /// This method can cast a dynamic value to a primitive type
  // We use the dynamic type here because we store the data as dynamic and cast its value to what we
  // expect to have.
  // ignore: avoid_annotating_with_dynamic
  static T? _castPrimitiveType<T>(dynamic jsonValue) {
    if (jsonValue is! T) {
      return null;
    }

    return jsonValue;
  }

  /// Call this method to dispose the streams
  @override
  Future<void> disposeLifeCycle() async {
    await Future.wait([
      ..._streamSubscriptions.map((sub) => sub.cancel()),
      _desiredKeeper.disposeLifeCycle(),
      _reportedKeeper.disposeLifeCycle(),
    ]);

    await super.disposeLifeCycle();
  }
}
