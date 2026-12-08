// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:ffi' as ffi;

import 'package:act_ffi_utility/act_ffi_utility.dart';
import 'package:ffi/ffi.dart';
import 'package:test/test.dart';

void main() {
  late RuntimeCallocRegister register;

  setUp(() => register = RuntimeCallocRegister());

  tearDown(() => register.freeAll());

  group("RuntimeCallocRegister.add", () {
    test("returns the pointer it is given, so it can be used inline", () {
      final pointer = calloc<ffi.Int32>();

      expect(register.add(pointer), same(pointer));
    });
  });

  group("RuntimeCallocRegister.freeAll", () {
    test("accepts to free a register which holds nothing", () {
      expect(register.freeAll, returnsNormally);
    });

    test("frees nothing twice", () {
      register.add(calloc<ffi.Int32>());
      register.freeAll();

      expect(register.freeAll, returnsNormally);
    });
  });

  group("RuntimeCallocRegister", () {
    test("is only equal to itself, whatever the pointers it holds", () {
      final other = RuntimeCallocRegister();

      expect(register, isNot(other));
      expect(register, equals(register));
    });

    test("keeps its hash code when a pointer is added", () {
      final before = register.hashCode;

      register.add(calloc<ffi.Int32>());

      expect(register.hashCode, before);
    });
  });
}
