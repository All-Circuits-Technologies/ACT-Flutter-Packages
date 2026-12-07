// SPDX-FileCopyrightText: 2024 Théo Magne <theo.magne@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_consent_manager/act_consent_manager.dart';
import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_intl/act_intl.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter/widgets.dart';

/// Abstract class which defines a builder for the consent manager specifying
/// the other managers that it depends on.
abstract class AbstractConsentBuilder<T extends AbstractConsentManager>
    extends AbsLifeCycleFactory<T> {
  /// Class constructor
  AbstractConsentBuilder(super.factory);

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  @override
  @mustCallSuper
  Iterable<Type> dependsOn() => [LoggerManager, LocalesManager];
}

/// Abstract class to store consent services and manage them in an application.
abstract class AbstractConsentManager<E extends Enum> extends AbsWithLifeCycleAndUi {
  /// Class logger category
  static const _loggerCategory = 'consent';

  /// Logs helper
  ///
  /// It is created in [initLifeCycle].
  late final LogsHelper _logsHelper;

  /// List of subscriptions to cancel on dispose
  final List<StreamSubscription> _subscriptions;

  /// Map of consent services
  final Map<E, AbstractConsentService> _services;

  /// List of required [StreamObserver] instances
  final List<StreamObserver> _observers;

  /// Class constructor
  AbstractConsentManager() : _services = {}, _observers = [], _subscriptions = [];

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    _logsHelper = LogsHelper(category: _loggerCategory);
    final services = await getConsentServices(_logsHelper);
    _services.addAll(services);

    await Future.wait(_services.values.map((service) => service.initLifeCycle()));

    _subscriptions.add(
      globalGetIt().get<LocalesManager>().currentLocaleStream.listen(_onCurrentLocaleUpdate),
    );
  }

  /// {@macro act_life_cycle.MixinUiLifeCycle.initAfterView}
  @override
  Future<void> initAfterView(BuildContext context) async {
    await super.initAfterView(context);

    await Future.wait(_services.values.map((service) => service.initAfterView(context)));
  }

  /// Get the service for a given [consentType] if it exists
  /// It's up to the implementation to make sure that the requested service
  /// is indeed implemented with the correct type.
  AbstractConsentService<T>? getService<T extends MixinConsentOptions>(E consentType) =>
      _services[consentType] as AbstractConsentService<T>?;

  /// {@template act_consent_manager.AbstractConsentManager.getConsentServices}
  /// Provide the [_services] map with the consent type as key and
  /// the service as value
  ///
  /// [logsHelper] is the logger of the manager: give it to each service, as its parent logger.
  /// {@endtemplate}
  @protected
  Future<Map<E, AbstractConsentService>> getConsentServices(LogsHelper logsHelper);

  /// This method must be implemented by the derived class to return a list of all the
  /// [StreamObserver] instances required by the service to determine the state of the consent.
  @protected
  void onRegisterObserver(StreamObserver observer) => _observers.add(observer);

  /// Reset the local consent info for all services when the current locale is updated.
  Future<void> _onCurrentLocaleUpdate(Locale locale) async {
    await Future.wait(_services.values.map((service) => service.resetLocalConsentInfo()));
  }

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  @override
  Future<void> disposeLifeCycle() async {
    await Future.wait(_services.values.map((service) => service.disposeLifeCycle()));
    await Future.wait(_observers.map((observer) => observer.disposeLifeCycle()));
    await Future.wait(_subscriptions.map((sub) => sub.cancel()));
    await super.disposeLifeCycle();
  }
}
