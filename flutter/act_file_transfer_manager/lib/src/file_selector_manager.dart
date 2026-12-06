// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:typed_data';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:file_selector/file_selector.dart';

/// Builder for the [FileSelectorManager]
class FileSelectorBuilder extends AbsLifeCycleFactory<FileSelectorManager> {
  /// Class constructor
  const FileSelectorBuilder() : super(FileSelectorManager.new);

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  @override
  Iterable<Type> dependsOn() => [LoggerManager];
}

/// Manager for file selection operations
class FileSelectorManager extends AbsWithLifeCycle {
  /// The logger category linked to the manager
  static const _loggerCategory = "fileSelector";

  /// The [LogsHelper] linked to the manager
  ///
  /// It is created in [initLifeCycle].
  late final LogsHelper _logsHelper;

  /// Class constructor
  FileSelectorManager();

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    _logsHelper = LogsHelper(category: _loggerCategory);
  }

  /// Open a file selector dialog
  Future<ResultWithBoolStatus<XFile>> openSelector({
    required List<String> allowedExtensions,
    required String label,
    bool strictOnExtensions = true,
  }) async {
    XFile? file;
    var anErrorOccurred = false;
    try {
      file = await openFile(
        acceptedTypeGroups: <XTypeGroup>[XTypeGroup(label: label, extensions: allowedExtensions)],
      );
    } catch (error) {
      _logsHelper.e("An error occurred when tried to open file selector: $error");
      anErrorOccurred = true;
    }

    if (anErrorOccurred) {
      return const ResultWithBoolStatus(status: BoolResultStatus.error);
    }

    if (file != null && strictOnExtensions) {
      final fileExtension = PathUtility.extensionWithoutDot(file.name);

      if (!allowedExtensions.contains(fileExtension)) {
        _logsHelper.w(
          "The selected file: ${file.name}, has not one of the allowed extension: "
          "$allowedExtensions",
        );
        return const ResultWithBoolStatus(status: BoolResultStatus.error);
      }
    }

    return ResultWithBoolStatus(status: BoolResultStatus.success, value: file);
  }

  /// Open a file selector dialog and get the selected file bytes
  Future<ResultWithBoolStatus<Uint8List>> openSelectorAndGetBytes({
    required List<String> allowedExtensions,
    required String label,
    bool strictOnExtensions = true,
  }) async {
    final result = await openSelector(
      allowedExtensions: allowedExtensions,
      label: label,
      strictOnExtensions: strictOnExtensions,
    );
    if (!result.status.isSuccess || result.value == null) {
      // We propagate the error or cancellation
      return ResultWithBoolStatus(status: result.status);
    }

    final file = result.value!;
    final bytes = await XFileUtilities.getBinaryFileContent(xFile: file, logger: _logsHelper);

    if (bytes == null) {
      return const ResultWithBoolStatus(status: BoolResultStatus.error);
    }

    return ResultWithBoolStatus(status: BoolResultStatus.success, value: bytes);
  }
}
