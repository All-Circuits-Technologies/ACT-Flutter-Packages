// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

/// This mixin provides a type for the server local directory configuration.
mixin MixinRemoteLocalVersFileType on Enum {
  /// {@template act_remote_local_vers_file_manager.MixinRemoteLocalVersFileType.dirId}
  /// The unique identifier for the directory type.
  /// This identifier is used to store and retrieve the directory options in the configuration.
  /// {@endtemplate}
  String get dirId;
}
