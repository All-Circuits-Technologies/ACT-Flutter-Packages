// SPDX-FileCopyrightText: 2020 - 2023 Sami Kouatli <sami.kouatli@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_local_storage_manager/act_local_storage_manager.dart';
import 'package:act_local_storage_manager/src/services/secrets_singleton.dart';
import 'package:act_logger_manager/act_logger_manager.dart';

/// Builder for creating the SecretsManager
abstract class AbstractSecretsBuilder<
  P extends AbstractPropertiesManager,
  E extends MixinStoresConf,
  T extends AbstractSecretsManager
>
    extends AbsLifeCycleFactory<T> {
  /// A factory to create a manager instance
  const AbstractSecretsBuilder(super.factory);

  /// List of manager dependence
  @override
  Iterable<Type> dependsOn() => [LoggerManager, P, E];
}

/// [AbstractSecretsManager] handles confidential data storage.
///
/// (for non-secret data, please see [AbstractPropertiesManager])
///
/// Each supported secret is accessible through a public member,
/// which provides a getter and a setter to read from secure storage and
/// save to secure storage respectively.
///
/// Data is not always accessible
/// -----------------------------
///
/// {@macro act_local_storage_manager.SecretsSingleton.exceptions}
abstract class AbstractSecretsManager extends AbsWithLifeCycle {
  /// Tell if the cleanup of the secrets of a previous install has failed and has to be tried again
  ///
  /// It is a property, because the secure storage is what couldn't be reached.
  static const _isCleanupPending = SharedPreferencesItem<bool>("secretsCleanupPending");

  /// This is the getter used to access the [AbstractPropertiesManager] of the project
  final AbstractPropertiesManager Function() propertiesGetter;

  /// This is the getter used to access the config manager of the project, which implements the
  /// [MixinStoresConf] mixin.
  final MixinStoresConf Function() confGetter;

  /// Builds an instance of [AbstractSecretsManager].
  ///
  /// You may want to use created instance as a singleton
  /// in order to save memory.
  const AbstractSecretsManager({required this.propertiesGetter, required this.confGetter})
    : super();

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();

    SecretsSingleton.createInstance();

    final isNeededToDeleteAll = confGetter().cleanSecretStorageWhenReinstall.load();
    if (isNeededToDeleteAll) {
      await _cleanPreviousInstall();
    }
  }

  /// Delete all stored secrets.
  ///
  /// Returns false if the secure storage cannot be cleared: the failure is logged and the secrets
  /// are kept.
  Future<bool> deleteAll() async => SecretsSingleton.instance.deleteAll();

  /// Delete the secrets of a previous install, on the first start of the application.
  ///
  /// This is required because of iOS keychain behaviour, which keeps the secrets of an application
  /// which is uninstalled.
  ///
  /// If the secrets can't be deleted, the next starts try again until they are.
  Future<void> _cleanPreviousInstall() async {
    // If the read failed, the value is null and we keep the secrets: they may be the ones of the
    // current install
    final isPendingResult = await _isCleanupPending.load();
    final isPending = isPendingResult.value ?? false;

    if (!propertiesGetter().isFirstStart && !isPending) {
      // The app has already been run, and the secrets of the previous install have been deleted
      return;
    }

    final isCleaned = await deleteAll();
    if (!isCleaned && !isPending) {
      await _isCleanupPending.store(true);
    } else if (isCleaned && isPending) {
      await _isCleanupPending.delete();
    }
  }
}
