// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_life_cycle/act_dart_life_cycle.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:test/test.dart';

/// A factory which declares no dependency.
class _ManagerFactory extends AbsLifeCycleFactory<_Manager> {
  /// Class constructor
  const _ManagerFactory() : super(_Manager.new);

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  ///
  /// The manager depends on no other manager.
  @override
  Iterable<Type> dependsOn() => const [];
}

/// A factory which declares a dependency on another manager.
class _DependentManagerFactory extends AbsLifeCycleFactory<_Manager> {
  /// Class constructor
  const _DependentManagerFactory() : super(_Manager.new);

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  ///
  /// The manager depends on `_OtherManager`.
  @override
  Iterable<Type> dependsOn() => const [_OtherManager];
}

/// A manager which says whether it has been initialised.
class _Manager extends AbsWithLifeCycle {
  /// Whether the life cycle of the manager was initialised.
  bool initialised;

  /// Class constructor
  _Manager() : initialised = false;

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  ///
  /// Marks the manager as initialised.
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    initialised = true;
  }
}

/// A factory whose manager fails to initialise.
class _FailingManagerFactory extends AbsLifeCycleFactory<_FailingManager> {
  /// Class constructor
  const _FailingManagerFactory() : super(_FailingManager.new);

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  ///
  /// The manager depends on no other manager.
  @override
  Iterable<Type> dependsOn() => const [];
}

/// A manager whose initialisation fails.
class _FailingManager extends AbsWithLifeCycle {
  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  ///
  /// Fails with a missing configuration exception once the parent has done its own step.
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    throw ActMissingConfigException("serverUrl");
  }
}

/// Another manager, only used as a declared dependency.
class _OtherManager extends AbsWithLifeCycle;

void main() {
  group("AbsLifeCycleFactory.asyncFactory", () {
    test("returns the manager built by the factory", () async {
      const factory = _ManagerFactory();

      final manager = await factory.asyncFactory();
      expect(manager, isA<_Manager>());
    });

    test("initialises the manager before returning it", () async {
      const factory = _ManagerFactory();

      final manager = await factory.asyncFactory();

      expect(manager.initialised, isTrue);
    });

    test("builds a new manager at every call", () async {
      const factory = _ManagerFactory();

      final manager = await factory.asyncFactory();
      final otherManager = await factory.asyncFactory();

      expect(manager, isNot(same(otherManager)));
    });

    test("lets the failure of an initialisation reach the caller", () async {
      const factory = _FailingManagerFactory();

      await expectLater(factory.asyncFactory(), throwsA(isA<ActMissingConfigException>()));
    });
  });

  group("AbsLifeCycleFactory.factory", () {
    test("builds a manager which has not been initialised yet", () {
      const factory = _ManagerFactory();

      expect(factory.factory().initialised, isFalse);
    });
  });

  group("AbsLifeCycleFactory.dependsOn", () {
    test("returns nothing when the manager depends on no other one", () {
      const factory = _ManagerFactory();

      expect(factory.dependsOn(), isEmpty);
    });

    test("returns the types the manager depends on", () {
      const factory = _DependentManagerFactory();

      expect(factory.dependsOn(), [_OtherManager]);
    });
  });
}
