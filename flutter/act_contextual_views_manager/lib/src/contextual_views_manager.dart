// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_contextual_views_manager/src/abstract_view_builder.dart';
import 'package:act_contextual_views_manager/src/models/abstract_view_context.dart';
import 'package:act_contextual_views_manager/src/models/view_display_result.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_router_manager/act_router_manager.dart';

/// This getter is used to get the router manager
typedef _RouterManagerGetter = AbstractRouterManager Function();

/// Builder linked to the contextual views manager
class ContextualViewsBuilder<R extends AbstractRouterManager>
    extends AbsLifeCycleFactory<ContextualViewsManager> {
  /// Class constructor
  /// The method expects an [AbstractViewBuilder] to use with the manager
  ContextualViewsBuilder({required AbstractViewBuilder viewBuilder})
    : super(
        () => ContextualViewsManager._(
          viewBuilder: viewBuilder,
          routerManagerGetter: globalGetIt().get<R>,
        ),
      );

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  @override
  Iterable<Type> dependsOn() => [R, LoggerManager];
}

/// This manager is used to display contextual views in the application.
/// The application has to define by itself how it wants to display those views
class ContextualViewsManager extends AbsWithLifeCycle {
  /// The category of the logs of the manager.
  static const _loggerCategory = "contextView";

  /// The view builder linked to the manager
  final AbstractViewBuilder _viewBuilder;

  /// This getter is used to get the router manager at the right time
  final _RouterManagerGetter _routerManagerGetter;

  /// This is the logs helper linked to the contextual views manager
  ///
  /// It is created in [initLifeCycle].
  late final LogsHelper _logsHelper;

  /// Class constructor
  ContextualViewsManager._({required this._viewBuilder, required this._routerManagerGetter});

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    _logsHelper = LogsHelper(category: _loggerCategory);

    await _viewBuilder.initBuilder(routerManager: _routerManagerGetter(), logsHelper: _logsHelper);
  }

  /// Ask to display a view thanks to the [AbstractViewContext] parameter given
  ///
  /// The meaning and usage of the [doAction] method depends of the [context]. The method returns
  /// a `ResultWithBoolStatus`.
  /// Its status is used by the delegated view to know if everything is alright.
  /// Its value has to be returned in the [ViewDisplayResult]
  Future<ViewDisplayResult<C>> display<C>({
    required AbstractViewContext context,
    DoActionDisplayCallback<C>? doAction,
  }) async => _viewBuilder.display<C>(context: context, doAction: doAction);

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  @override
  Future<void> disposeLifeCycle() async {
    final futures = <Future>[_viewBuilder.disposeLifeCycle()];

    await Future.wait(futures);

    await super.disposeLifeCycle();
  }
}
