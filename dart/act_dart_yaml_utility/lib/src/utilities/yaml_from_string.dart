// SPDX-FileCopyrightText: 2024 - 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_dart_yaml_utility/src/utilities/yaml_to_standard_obj.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:yaml/yaml.dart';

/// This class contains useful methods to load JSON objects from YAML file content
sealed class YamlFromString {
  /// Parse a YAML from [content] and return a JSON like the `jsonDecode` method can return.
  ///
  /// The result is an error when [content] can't be parsed. On success, the value is null when the
  /// document holds no value: an empty content, only comments, or an explicit `null` or `~`.
  ///
  /// When [content] can't be parsed, the error is logged with [logger] if it is given.
  static ResultWithBoolStatus<dynamic> tryFromYaml(String content, {MixinActLogger? logger}) {
    ResultWithBoolStatus<dynamic> result;
    try {
      final yamlContent = loadYaml(content);
      final jsonContent = YamlToStandardObj.fromYamlValue(yamlContent);

      result = ResultWithBoolStatus(status: BoolResultStatus.success, value: jsonContent);
    } catch (error) {
      logger?.w("The YAML content can't be parsed: $error");
      result = const ResultWithBoolStatus(status: BoolResultStatus.error);
    }

    return result;
  }

  /// Parse a YAML from [content] whose root is expected to be a JSON object.
  ///
  /// The result is an error when [content] can't be parsed or when its root isn't a JSON object.
  /// On success, the value is an empty map when the document holds no value: an empty content,
  /// only comments, or an explicit `null` or `~`.
  ///
  /// When [content] can't be parsed, the error is logged with [logger] if it is given.
  static BoolResultWithRequiredValue<Map<String, dynamic>> tryFromYamlMap(
    String content, {
    MixinActLogger? logger,
  }) {
    final result = tryFromYaml(content, logger: logger);
    if (result.status.isError) {
      return const BoolResultWithRequiredValue.error();
    }

    final value = result.value;
    if (value == null) {
      return const BoolResultWithRequiredValue(
        status: BoolResultStatus.success,
        value: <String, dynamic>{},
      );
    }

    if (value is! Map<String, dynamic>) {
      return const BoolResultWithRequiredValue.error();
    }

    return BoolResultWithRequiredValue(status: BoolResultStatus.success, value: value);
  }

  /// Parse a YAML from [content] whose root is expected to be a JSON objects list.
  ///
  /// The result is an error when [content] can't be parsed or when its root isn't a list. On
  /// success, the value is an empty list when the document holds no value: an empty content, only
  /// comments, or an explicit `null` or `~`.
  ///
  /// When [content] can't be parsed, the error is logged with [logger] if it is given.
  static BoolResultWithRequiredValue<List<dynamic>> tryFromYamlList(
    String content, {
    MixinActLogger? logger,
  }) {
    final result = tryFromYaml(content, logger: logger);
    if (result.status.isError) {
      return const BoolResultWithRequiredValue.error();
    }

    final value = result.value;
    if (value == null) {
      return const BoolResultWithRequiredValue(status: BoolResultStatus.success, value: []);
    }

    if (value is! List<dynamic>) {
      return const BoolResultWithRequiredValue.error();
    }

    return BoolResultWithRequiredValue(status: BoolResultStatus.success, value: value);
  }
}
