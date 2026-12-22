// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

/// The watcher state
enum WatcherState {
  /// This means that the watcher has no handler attached
  sleep,

  /// This means that at least one handler is linked to the watcher
  awake,
}
