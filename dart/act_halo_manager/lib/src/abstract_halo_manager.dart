// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_life_cycle/act_dart_life_cycle.dart';
import 'package:act_halo_manager/src/errors/act_halo_manager_init_exception.dart';
import 'package:act_halo_manager/src/features/halo_request_to_device_feature.dart';
import 'package:act_halo_manager/src/models/halo_manager_config.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:meta/meta.dart';

/// The HALO manager builder
abstract class AbstractHaloBuilder<T extends AbstractHaloManager> extends AbsLifeCycleFactory<T> {
  /// The class constructor
  AbstractHaloBuilder(super.factory);

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  @override
  Iterable<Type> dependsOn() => [LoggerManager];
}

/// The HALO manager to override in order to specify the implementation of the protocol
/// The HardwareType template can be enum which list all the hardware layer which can be used to
/// exchange information with the device
abstract class AbstractHaloManager<HardwareType> extends AbsWithLifeCycle {
  /// The logger category linked to the manager
  static const _loggerCategory = "halo";

  /// The [LogsHelper] linked to the manager
  ///
  /// It is available once [initLifeCycle] is over. The HALO features and the hardware layers log
  /// with sub loggers of this logger: give it to them when you build them.
  late final LogsHelper logsHelper;

  /// The config needed by the HALO manager
  ///
  /// It is available once [initLifeCycle] is over
  late final HaloManagerConfig<HardwareType> haloManagerConfig;

  /// The request to device feature
  ///
  /// It is available once [initLifeCycle] is over
  late final HaloRequestToDeviceFeature<HardwareType> requestToDeviceFeature;

  /// Whether [haloManagerConfig] has been assigned
  bool _isConfigAssigned;

  /// Class constructor
  AbstractHaloManager() : _isConfigAssigned = false, super();

  /// The init manager, the [initHaloManagerConfig] and [createRequestToDeviceFeature] are called
  /// in it
  ///
  /// Throws an [ActHaloManagerInitException] if the application could not build the configuration:
  /// the HALO features can't work without it.
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    logsHelper = LogsHelper(category: _loggerCategory);
    final config = await initHaloManagerConfig();

    if (config == null) {
      const message =
          "A problem occurred when initializing the HALO manager and trying to get the "
          "configuration";
      logsHelper.e(message);
      throw ActHaloManagerInitException(message);
    }

    haloManagerConfig = config;
    _isConfigAssigned = true;

    requestToDeviceFeature = await createRequestToDeviceFeature(haloManagerConfig: config);
  }

  /// {@template act_halo_manager.AbstractHaloManager.initHaloManagerConfig}
  /// This method is helpful to define the Halo Manager config, if a problem occurred, the method
  /// has to return null
  /// {@endtemplate}
  @protected
  Future<HaloManagerConfig<HardwareType>?> initHaloManagerConfig();

  /// This method may be overridden to define a derived Request to Device feature (in the case, you
  /// define default request method)
  ///
  /// The feature should be given the [logsHelper] as parent logger.
  @protected
  Future<HaloRequestToDeviceFeature<HardwareType>> createRequestToDeviceFeature({
    required HaloManagerConfig<HardwareType> haloManagerConfig,
  }) async => HaloRequestToDeviceFeature<HardwareType>(
    haloManagerConfig: haloManagerConfig,
    parentLogger: logsHelper,
  );

  /// To call to dispose the manager
  @override
  Future<void> disposeLifeCycle() async {
    final futures = <Future>[];

    if (_isConfigAssigned) {
      futures.add(haloManagerConfig.hardwareLayer.disposeLifeCycle());
    }

    await Future.wait(futures);
    await super.disposeLifeCycle();
  }
}
