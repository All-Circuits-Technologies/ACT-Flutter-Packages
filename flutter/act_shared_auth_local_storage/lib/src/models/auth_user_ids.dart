// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:equatable/equatable.dart';

/// This object contains the user ids and it's used to store them in the secure local storage.
class AuthUserIds extends Equatable {
  /// The logger category linked to the class, used when the caller gives no logger
  static const _loggerCategory = "authUserIds";

  /// This is the key used to stringify or parse the username from a JSON object
  static const _usernameKey = "username";

  /// This is the key used to stringify or parse the password from a JSON object
  static const _passwordKey = "password";

  /// The stored username
  final String username;

  /// The stored password
  final String password;

  /// Class constructor
  const AuthUserIds({required this.username, required this.password});

  /// Transform the current object to a JSON object
  Map<String, dynamic> toJson() => {_usernameKey: username, _passwordKey: password};

  /// Parse a JSON object to create a [AuthUserIds]
  ///
  /// The parsing problems are logged with [logger], or with a logger of the class when it's null.
  static AuthUserIds? fromJson(Map<String, dynamic> json, {MixinActLogger? logger}) {
    final parsingLogger = _resolveLogger(logger);
    final username = JsonUtility.getNotNullOnePrimaryElement<String>(
      json: json,
      key: _usernameKey,
      logger: parsingLogger,
    );

    final password = JsonUtility.getNotNullOnePrimaryElement<String>(
      json: json,
      key: _passwordKey,
      logger: parsingLogger,
    );

    if (username == null || password == null) {
      parsingLogger.w(
        "A problem occurred when tried to get the authentication user ids from the given JSON",
      );
      return null;
    }

    return AuthUserIds(username: username, password: password);
  }

  /// Get the logger to log with: the one given by the caller, or a logger of the model
  static MixinActLogger _resolveLogger(MixinActLogger? logger) =>
      logger ?? LogsHelper(category: _loggerCategory);

  /// Object properties
  @override
  List<Object?> get props => [username, password];
}
