// SPDX-FileCopyrightText: 2024 Théo Magne <theo.magne@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:io';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_remote_storage_manager/src/models/cache_storage_config.dart';
import 'package:act_remote_storage_manager/src/services/cache_with_images_manager.dart';
import 'package:act_remote_storage_manager/src/services/storage/mixin_storage_service.dart';
import 'package:act_remote_storage_manager/src/services/storage_http_file_service.dart';
import 'package:act_remote_storage_manager/src/types/storage_request_result.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Cache service to handle the caching of files. It uses the [CacheWithImagesManager] to handle the
/// logic of caching files. The [CacheService] is a wrapper around the [CacheWithImagesManager] to
/// provide an httpFileService that will use the method implemented in our storageService.
///
/// The [CacheWithImagesManager] only adds methods and no properties. Therefore, its ok to add it,
/// even if we don't use the cache service for images.
class CacheService extends AbsWithLifeCycle {
  /// This is the log category linked to the cache service, a sub category of the one of the storage
  /// manager
  static const _loggerCategory = "cache";

  /// Instance of [CacheWithImagesManager] to handle the logic of caching files.
  final CacheWithImagesManager _cacheManager;

  /// The logger the service creates its own logger from, the one of the storage manager
  final LogsHelper _parentLogsHelper;

  /// This is the logs helper linked to the cache service
  ///
  /// It is a sub logger of the parent logger, created in [initLifeCycle].
  late final LogsHelper _logsHelper;

  /// Factory method to create a [CacheService].
  factory CacheService({
    required CacheStorageConfig cacheConfig,
    required MixinStorageService storageService,
    required LogsHelper parentLogger,
  }) {
    // Create a the httpFileService that will use the method implemented in the storageService.
    final httpFileService = StorageHttpFileService(storageService: storageService);

    // Create the actual cache manager with the provided parameters and the httpFileService.
    final cacheManager = CacheWithImagesManager(
      Config(
        cacheConfig.key,
        stalePeriod: cacheConfig.stalePeriod,
        maxNrOfCacheObjects: cacheConfig.maxNbOfCachedObjects,
        fileService: httpFileService,
      ),
    );

    return CacheService._(cacheManager: cacheManager, parentLogsHelper: parentLogger);
  }

  /// Constructor for [CacheService].
  CacheService._({required this._cacheManager, required this._parentLogsHelper}) : super();

  /// Init the service
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    _logsHelper = _parentLogsHelper.createSubLogger(subCategory: _loggerCategory);
    _logsHelper.i('Using cache service.');
  }

  /// Get a file based on a [fileId] from the cache or download it if it is not present.
  ///
  /// If the status is [StorageRequestResult.ok], the value is the downloaded file. Otherwise, the
  /// status is [StorageRequestResult.genericError] and there is no value.
  Future<ResultWithStatus<StorageRequestResult, File>> getFile(String fileId) async {
    ResultWithStatus<StorageRequestResult, File> fileResult;
    try {
      final file = await _cacheManager.getSingleFile(fileId);
      fileResult = ResultWithStatus(status: StorageRequestResult.ok, value: file);
    } catch (error) {
      _logsHelper.e('Failed to get the file $fileId: $error');
      fileResult = const ResultWithStatus(status: StorageRequestResult.genericError);
    }

    return fileResult;
  }

  /// Get an image file based on a [fileId] from the cache or download it if it is not present.
  ///
  /// If the status is [StorageRequestResult.ok], the value is the downloaded file. Otherwise, the
  /// status is [StorageRequestResult.genericError] and there is no value.
  ///
  /// {@template act_remote_storage_manager.CacheService.getImageFile.size}
  /// In case we use the cache and [maxWidth] and [maxHeight] are not null, the image file is
  /// retrieved from the distant server and stored with its default size and the size asked.
  /// Therefore:
  ///
  /// - if you ask again the same size, it will return the image with the right size
  /// - if you ask a new size, because you already retrieved the default size, it will use it and
  ///   store in cache the new size before returning it.
  ///
  /// The [maxWidth] and [maxHeight] values given must have been multiplied with the device pixel
  /// ratio or you will get blurry images.
  /// {@endtemplate}
  Future<ResultWithStatus<StorageRequestResult, File>> getImageFile(
    String fileId, {
    int? maxWidth,
    int? maxHeight,
  }) async {
    FileResponse? fileResponse;
    try {
      fileResponse = await _cacheManager
          .getImageFile(fileId, maxHeight: maxHeight, maxWidth: maxWidth)
          .last;
    } catch (error) {
      _logsHelper.e('Failed to get the image file $fileId: $error');
      fileResponse = null;
    }

    if (fileResponse == null) {
      return const ResultWithStatus(status: StorageRequestResult.genericError);
    }

    if (fileResponse is! FileInfo) {
      _logsHelper.e("The image file response retrieved for: $fileId, is not a FileInfo");
      return const ResultWithStatus(status: StorageRequestResult.genericError);
    }

    return ResultWithStatus(status: StorageRequestResult.ok, value: fileResponse.file);
  }

  /// Clear the file [fileId] from cache
  Future<void> clearFileFromCache(String fileId) async {
    try {
      await _cacheManager.removeFile(fileId);
    } catch (error) {
      _logsHelper.e("A problem occurred when tried to remove the file: $fileId, from cache");
    }
  }

  /// Dispose the [_cacheManager].
  @override
  Future<void> disposeLifeCycle() async {
    await _cacheManager.store.dispose();
    return super.disposeLifeCycle();
  }
}
