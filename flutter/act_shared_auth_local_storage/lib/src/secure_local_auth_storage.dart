// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_foundation/act_foundation.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_local_storage_manager/act_local_storage_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:act_shared_auth_local_storage/src/mixins/mixin_auth_local_storage_conf.dart';
import 'package:act_shared_auth_local_storage/src/mixins/mixin_auth_secrets.dart';
import 'package:act_shared_auth_local_storage/src/models/auth_user_ids.dart';

/// This is the implementation of [MixinAuthStorageService] with the secure local storage
class SecureLocalAuthStorage<C extends MixinAuthLocalStorageConf, S extends MixinAuthSecrets>
    with MixinAuthStorageService {
  /// The logger category linked to the storage
  static const _loggerCategory = "secureAuthStorage";

  /// The config manager
  final C _confManager;

  /// The secrets manager
  final S _secretsManager;

  /// The item the tokens are kept in
  late final SecretItemWithParser<AuthTokens, String> _tokensItem;

  /// The logger of the storage.
  ///
  /// It's a sub logger of the parent logger given to the constructor, or a logger on its own when
  /// there is no parent logger.
  final MixinActLogger _storageLogger;

  /// Class constructor
  ///
  /// [tokensItem] is the item the tokens are kept in, [MixinAuthSecrets.authTokens] when it's not
  /// given. An application which holds two sets of tokens, for instance the ones of its identity
  /// provider and the ones of its server, declares a second item in its secrets manager and hands
  /// it to a second storage, instead of copying this class to write under another key.
  ///
  /// [parentLogger] is the logger the storage creates its own logger from, usually the one of the
  /// auth manager which owns it. When it's null, the storage logs with a logger which hasn't any
  /// parent.
  SecureLocalAuthStorage({
    SecretItemWithParser<AuthTokens, String>? tokensItem,
    MixinActLogger? parentLogger,
  }) : _confManager = globalGetIt().get<C>(),
       _secretsManager = globalGetIt().get<S>(),
       _storageLogger =
           parentLogger?.createAbsSubLogger(subCategory: _loggerCategory) ??
           LogsHelper(category: _loggerCategory) {
    _tokensItem = tokensItem ?? _secretsManager.authTokens;
  }

  /// {@macro act_shared_auth.MixinAuthStorageService.isUserIdsStorageSupported}
  @override
  Future<bool> isUserIdsStorageSupported() async => _confManager.saveUserIdsInStorage.load();

  /// {@macro act_shared_auth.MixinAuthStorageService.storeTokens}
  @override
  Future<bool> storeTokens({required AuthTokens tokens}) async {
    await _tokensItem.store(tokens);
    return true;
  }

  /// {@macro act_shared_auth.MixinAuthStorageService.loadTokens}
  @override
  Future<AuthTokens?> loadTokens() async {
    // If the read failed, the storage logged it and we have no tokens
    final tokensResult = await _tokensItem.load();
    return tokensResult.value;
  }

  /// {@macro act_shared_auth.MixinAuthStorageService.clearTokens}
  @override
  Future<void> clearTokens() async {
    // If the delete failed, the storage logged it
    await _tokensItem.delete();
  }

  /// {@macro act_shared_auth.MixinAuthStorageService.storeTokens}
  @override
  Future<bool> storeUserIds({required String username, required String password}) async {
    final isStorageSupported = await isUserIdsStorageSupported();
    if (!isStorageSupported) {
      _storageLogger.w("The storage of the user ids isn't supported, can't store the information");
      return false;
    }

    await _secretsManager.authIds.store(AuthUserIds(username: username, password: password));
    return true;
  }

  /// {@macro act_shared_auth.MixinAuthStorageService.loadUserIds}
  @override
  Future<({String password, String username})?> loadUserIds() async {
    final isStorageSupported = await isUserIdsStorageSupported();
    if (!isStorageSupported) {
      _storageLogger.w("The storage of the user ids isn't supported, can't load the information");
      return null;
    }

    // If the read failed, the storage logged it and we have no ids
    final userIdsResult = await _secretsManager.authIds.load();
    final userIds = userIdsResult.value;
    if (userIds == null) {
      // No auth ids stored in memory
      return null;
    }

    return (username: userIds.username, password: userIds.password);
  }

  /// {@macro act_shared_auth.MixinAuthStorageService.clearUserIds}
  @override
  Future<void> clearUserIds() async {
    final isStorageSupported = await isUserIdsStorageSupported();
    if (!isStorageSupported) {
      _storageLogger.w("The storage of the user ids isn't supported, can't clear the information");
      return;
    }

    await _secretsManager.authIds.delete();
  }
}
