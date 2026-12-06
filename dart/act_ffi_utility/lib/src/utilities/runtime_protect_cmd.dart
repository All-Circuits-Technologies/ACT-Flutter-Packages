// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_ffi_utility/src/models/runtime_calloc_register.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_logger_manager/act_logger_manager.dart';

/// This utility class provides common functionality for protecting runtime command calls.
///
/// Each method takes an optional [MixinActLogger] to log the exceptions with: when it's null, the
/// utility logs with a logger of its own.
sealed class RuntimeProtectCmd {
  /// The logger category linked to this utility, used when the caller gives no logger
  static const _loggerCategory = "runtimeProtect";

  /// {@template act_ffi_utility.RuntimeProtectCmd.protect}
  /// Helper to safely call a runtime command that returns a value, catching any exceptions.
  /// {@endtemplate}
  ///
  /// Returns null when the command threw (the exception is logged with [logger]),
  /// or when it answered null.
  static T? protect<T>(T Function() cmd, {String? description, MixinActLogger? logger}) {
    T? result;
    try {
      result = cmd();
    } catch (error) {
      _resolveLogger(logger).w(
        "An exception occurred during a runtime command call"
        "${description != null ? ' ($description)' : ''}: $error",
      );
    }

    return result;
  }

  /// {@macro act_ffi_utility.RuntimeProtectCmd.protect}
  ///
  /// Call [protect] and Returns [defaultValue] if an exception occurs.
  static T protectWithDefault<T>(
    T Function() cmd, {
    required T defaultValue,
    String? description,
    MixinActLogger? logger,
  }) => RuntimeProtectCmd.protect<T>(cmd, description: description, logger: logger) ?? defaultValue;

  /// {@macro act_ffi_utility.RuntimeProtectCmd.protect}
  ///
  /// {@template act_ffi_utility.RuntimeProtectCmd.protectWithCalloc}
  /// Add a [RuntimeCallocRegister] to the command, allowing it to allocate memory with calloc and
  /// ensuring it is freed after the call.
  /// {@endtemplate}
  ///
  /// Returns null when the command threw (the exception is logged with [logger]),
  /// or when it answered null.
  static T? protectWithCalloc<T>(
    T Function(RuntimeCallocRegister register) cmd, {
    String? description,
    MixinActLogger? logger,
  }) {
    final register = RuntimeCallocRegister();
    T? result;
    try {
      result = cmd(register);
    } catch (error) {
      _resolveLogger(logger).w(
        "An exception occurred during a runtime command call with calloc"
        "${description != null ? ' ($description)' : ''}: $error",
      );
    }

    register.freeAll();

    return result;
  }

  /// {@macro act_ffi_utility.RuntimeProtectCmd.protect}
  ///
  /// {@macro act_ffi_utility.RuntimeProtectCmd.protectWithCalloc}
  ///
  /// Call [protectWithCalloc] and Returns [defaultValue] if an exception occurs.
  static T protectWithCallocAndDefault<T>(
    T Function(RuntimeCallocRegister register) cmd, {
    required T defaultValue,
    String? description,
    MixinActLogger? logger,
  }) =>
      RuntimeProtectCmd.protectWithCalloc<T>(cmd, description: description, logger: logger) ??
      defaultValue;

  /// Get the logger to log with: the one given by the caller, or a logger of the utility
  static MixinActLogger _resolveLogger(MixinActLogger? logger) =>
      logger ?? LogsHelper(category: _loggerCategory);
}
