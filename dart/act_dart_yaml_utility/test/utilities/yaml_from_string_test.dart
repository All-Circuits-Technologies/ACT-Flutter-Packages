// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_dart_test_utility/act_dart_test_utility.dart';
import 'package:act_dart_yaml_utility/act_dart_yaml_utility.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:test/test.dart';

/// The contents of a valid YAML document which holds no value
const _emptyDocuments = ["", "   \n  ", "# only a comment\n", "~", "null"];

/// A content the YAML parser can't parse
const _invalidContent = "a:\n  - 1\n b: 2";

void main() {
  group("YamlFromString.tryFromYaml", () {
    test("parses a YAML object", () {
      final result = YamlFromString.tryFromYaml("a: 1\nb: two");

      expect(result.status, BoolResultStatus.success);
      expect(result.value, {"a": 1, "b": "two"});
    });

    test("parses a YAML list", () {
      expect(YamlFromString.tryFromYaml("- 1\n- 2").value, [1, 2]);
    });

    test("parses a JSON content, which is valid YAML", () {
      expect(YamlFromString.tryFromYaml('{"a": 1}').value, {"a": 1});
    });

    test("drops the comments", () {
      expect(YamlFromString.tryFromYaml("# a comment\na: 1").value, {"a": 1});
    });

    test("returns plain Dart objects and not YAML ones", () {
      final value = YamlFromString.tryFromYaml("a:\n  b: 1").value;

      expect(value, isA<Map<String, dynamic>>());
      expect((value as Map<String, dynamic>)["a"], isA<Map<String, dynamic>>());
    });

    test("succeeds with a null value when the document holds no value", () {
      for (final content in _emptyDocuments) {
        final result = YamlFromString.tryFromYaml(content);

        expect(result.status, BoolResultStatus.success, reason: "content: '$content'");
        expect(result.value, isNull, reason: "content: '$content'");
      }
    });

    test("fails when the content is not YAML", () {
      final result = YamlFromString.tryFromYaml(_invalidContent);

      expect(result.status, BoolResultStatus.error);
      expect(result.value, isNull);
    });
  });

  group("YamlFromString logger", () {
    test("warns through the logger when the content can't be parsed", () {
      final logger = FakeLogger();

      YamlFromString.tryFromYaml(_invalidContent, logger: logger);

      expect(logger.recordsAtLevel(LogsLevel.warn).length, 1);
    });

    test("warns through the logger when the content of a map can't be parsed", () {
      final logger = FakeLogger();

      YamlFromString.tryFromYamlMap(_invalidContent, logger: logger);

      expect(logger.recordsAtLevel(LogsLevel.warn).length, 1);
    });

    test("warns through the logger when the content of a list can't be parsed", () {
      final logger = FakeLogger();

      YamlFromString.tryFromYamlList(_invalidContent, logger: logger);

      expect(logger.recordsAtLevel(LogsLevel.warn).length, 1);
    });

    test("writes nothing when the content is parsed", () {
      final logger = FakeLogger();

      YamlFromString.tryFromYaml("a: 1", logger: logger);

      expect(logger.records, isEmpty);
    });
  });

  group("YamlFromString.tryFromYamlMap", () {
    test("returns the object at the root of the content", () {
      final result = YamlFromString.tryFromYamlMap("a: 1");

      expect(result.status, BoolResultStatus.success);
      expect(result.value, {"a": 1});
    });

    test("succeeds with an empty map when the document holds no value", () {
      for (final content in _emptyDocuments) {
        final result = YamlFromString.tryFromYamlMap(content);

        expect(result.status, BoolResultStatus.success, reason: "content: '$content'");
        expect(result.value, isEmpty, reason: "content: '$content'");
      }
    });

    test("fails when the root is a list", () {
      expect(YamlFromString.tryFromYamlMap("- 1").status, BoolResultStatus.error);
    });

    test("fails when the root is a scalar", () {
      expect(YamlFromString.tryFromYamlMap("42").status, BoolResultStatus.error);
    });

    test("fails when the content is not YAML", () {
      expect(YamlFromString.tryFromYamlMap(_invalidContent).status, BoolResultStatus.error);
    });
  });

  group("YamlFromString.tryFromYamlList", () {
    test("returns the list at the root of the content", () {
      final result = YamlFromString.tryFromYamlList("- 1\n- 2");

      expect(result.status, BoolResultStatus.success);
      expect(result.value, [1, 2]);
    });

    test("succeeds with an empty list when the document holds no value", () {
      for (final content in _emptyDocuments) {
        final result = YamlFromString.tryFromYamlList(content);

        expect(result.status, BoolResultStatus.success, reason: "content: '$content'");
        expect(result.value, isEmpty, reason: "content: '$content'");
      }
    });

    test("fails when the root is an object", () {
      expect(YamlFromString.tryFromYamlList("a: 1").status, BoolResultStatus.error);
    });

    test("fails when the root is a scalar", () {
      expect(YamlFromString.tryFromYamlList("42").status, BoolResultStatus.error);
    });

    test("fails when the content is not YAML", () {
      expect(YamlFromString.tryFromYamlList(_invalidContent).status, BoolResultStatus.error);
    });
  });
}
