// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// A manager which only takes the default UI life cycle of the mixin.
class _PlainManager extends AbsWithLifeCycle with MixinUiLifeCycle;

/// A manager which records the order of the steps of its whole life cycle.
class _RecordingManager extends AbsWithLifeCycle with MixinUiLifeCycle {
  /// The steps the manager ran, in the order it ran them.
  final List<String> steps;

  /// The context [initAfterView] was called with.
  BuildContext? seenContext;

  /// The error the manager was told the fatal error page will show.
  Object? seenError;

  /// Class constructor
  _RecordingManager() : steps = [];

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  ///
  /// Records the "init" step once the parent has done its own.
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    steps.add("init");
  }

  /// {@macro act_life_cycle.MixinUiLifeCycle.initAfterManagersAndBeforeViews}
  ///
  /// Records the step once the parent has done its own.
  @override
  Future<void> initAfterManagersAndBeforeViews() async {
    await super.initAfterManagersAndBeforeViews();
    steps.add("initAfterManagersAndBeforeViews");
  }

  /// {@macro act_life_cycle.MixinUiLifeCycle.initAfterView}
  ///
  /// Records the step and the context it was given, once the parent has done its own.
  @override
  Future<void> initAfterView(BuildContext context) async {
    await super.initAfterView(context);
    steps.add("initAfterView");
    seenContext = context;
  }

  /// {@macro act_life_cycle.MixinUiLifeCycle.onFatalErrorPageWillShow}
  ///
  /// Records the step and the error it was given, once the parent has done its own.
  @override
  Future<void> onFatalErrorPageWillShow(Object error) async {
    await super.onFatalErrorPageWillShow(error);
    steps.add("onFatalErrorPageWillShow");
    seenError = error;
  }

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  ///
  /// Records the "dispose" step, then lets the parent do its own.
  @override
  Future<void> disposeLifeCycle() async {
    steps.add("dispose");
    await super.disposeLifeCycle();
  }
}

/// A widget which gives its context to [onContext] when it is built.
class _ContextProvider extends StatelessWidget {
  /// The callback which receives the context of the widget.
  final void Function(BuildContext context) onContext;

  /// Class constructor
  const _ContextProvider(this.onContext);

  /// Give the context to [onContext] and build nothing.
  @override
  Widget build(BuildContext context) {
    onContext(context);
    return const SizedBox.shrink();
  }
}

void main() {
  group("MixinUiLifeCycle.initAfterManagersAndBeforeViews", () {
    test("completes without doing anything when it is not overridden", () async {
      final manager = _PlainManager();

      await expectLater(manager.initAfterManagersAndBeforeViews(), completes);
    });

    test("runs the step of the derived class", () async {
      final manager = _RecordingManager();

      await manager.initAfterManagersAndBeforeViews();

      expect(manager.steps, ["initAfterManagersAndBeforeViews"]);
    });
  });

  group("MixinUiLifeCycle.initAfterView", () {
    testWidgets("completes without doing anything when it is not overridden", (tester) async {
      final manager = _PlainManager();
      late BuildContext viewContext;

      await tester.pumpWidget(_ContextProvider((context) => viewContext = context));

      await expectLater(manager.initAfterView(viewContext), completes);
    });

    testWidgets("gives the context of the view to the derived class", (tester) async {
      final manager = _RecordingManager();
      late BuildContext viewContext;

      await tester.pumpWidget(_ContextProvider((context) => viewContext = context));
      await manager.initAfterView(viewContext);

      expect(manager.seenContext, viewContext);
    });
  });

  group("MixinUiLifeCycle.onFatalErrorPageWillShow", () {
    test("completes without doing anything when it is not overridden", () async {
      final manager = _PlainManager();

      await expectLater(manager.onFatalErrorPageWillShow(StateError("a failure")), completes);
    });

    test("gives the error to the derived class", () async {
      final manager = _RecordingManager();
      final error = StateError("a failure");

      await manager.onFatalErrorPageWillShow(error);

      expect(manager.seenError, same(error));
      expect(manager.steps, ["onFatalErrorPageWillShow"]);
    });
  });

  group("MixinUiLifeCycle", () {
    testWidgets("runs the four steps of the life cycle in order", (tester) async {
      final manager = _RecordingManager();
      late BuildContext viewContext;

      await tester.pumpWidget(_ContextProvider((context) => viewContext = context));
      await manager.initLifeCycle();
      await manager.initAfterManagersAndBeforeViews();
      await manager.initAfterView(viewContext);
      await manager.disposeLifeCycle();

      expect(manager.steps, [
        "init",
        "initAfterManagersAndBeforeViews",
        "initAfterView",
        "dispose",
      ]);
    });

    test("only applies to the managers which have a life cycle", () {
      expect(_PlainManager(), isA<AbsWithLifeCycle>());
    });
  });
}
