// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_utility/src/watchers/on_release_watcher.dart';
import 'package:act_dart_utility/src/watchers/shared_handler.dart';

/// A handler for the [OnReleaseWatcher], created by [OnReleaseWatcher.generateHandler]
abstract interface class OnReleaseHandler implements SharedHandler;
