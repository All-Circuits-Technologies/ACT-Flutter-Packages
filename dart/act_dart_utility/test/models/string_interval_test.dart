// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:test/test.dart';

void main() {
  group("StringInterval", () {
    test("derives the end index from the start index and the length", () {
      const interval = StringInterval(key: "ber", startIdx: 3, length: 3);

      expect(interval.endIdx, 5);
    });

    test("covers a single character when the length is one", () {
      const interval = StringInterval(key: "a", startIdx: 2, length: 1);

      expect(interval.startIdx, 2);
      expect(interval.endIdx, 2);
    });

    test("keeps the end index it is given", () {
      const interval = StringInterval.withEndIdx(key: null, startIdx: 0, endIdx: 2);

      expect(interval.endIdx, 2);
    });

    test("accepts an interval without any key", () {
      expect(const StringInterval.withEndIdx(key: null, startIdx: 0, endIdx: 1).key, isNull);
    });
  });

  group("StringInterval equality", () {
    test("is equal to an interval with the same key and bounds", () {
      const interval = StringInterval(key: "ber", startIdx: 3, length: 3);
      const same = StringInterval.withEndIdx(key: "ber", startIdx: 3, endIdx: 5);

      expect(interval, same);
      expect(interval.hashCode, same.hashCode);
    });

    test("differs from an interval with another key", () {
      const interval = StringInterval(key: "ber", startIdx: 3, length: 3);
      const other = StringInterval(key: "bar", startIdx: 3, length: 3);

      expect(interval, isNot(other));
    });

    test("differs from an interval with another start index", () {
      const interval = StringInterval(key: "ber", startIdx: 3, length: 3);
      const other = StringInterval(key: "ber", startIdx: 4, length: 3);

      expect(interval, isNot(other));
    });

    test("differs from an interval with another end index", () {
      const interval = StringInterval(key: "ber", startIdx: 3, length: 3);
      const other = StringInterval(key: "ber", startIdx: 3, length: 4);

      expect(interval, isNot(other));
    });
  });

  group("StringInterval.placeInRelationToInterval", () {
    test("returns zero for an index inside the interval", () {
      const interval = StringInterval(key: "ber", startIdx: 3, length: 3);

      expect(interval.placeInRelationToInterval(3), 0);
      expect(interval.placeInRelationToInterval(4), 0);
      expect(interval.placeInRelationToInterval(5), 0);
    });

    test("returns a negative value for an index before the interval", () {
      const interval = StringInterval(key: "ber", startIdx: 3, length: 3);

      expect(interval.placeInRelationToInterval(2), -1);
    });

    test("returns a positive value for an index after the interval", () {
      const interval = StringInterval(key: "ber", startIdx: 3, length: 3);

      expect(interval.placeInRelationToInterval(6), 1);
    });
  });

  group("StringInterval.getIntervalString", () {
    test("returns the characters the interval covers", () {
      const interval = StringInterval(key: "ber", startIdx: 3, length: 3);

      expect(interval.getIntervalString("Cumbersome"), "ber");
    });

    test("returns a single character for an interval of one", () {
      const interval = StringInterval(key: "C", startIdx: 0, length: 1);

      expect(interval.getIntervalString("Cumbersome"), "C");
    });
  });
}
