// SPDX-FileCopyrightText: 2024 Théo Magne <theo.magne@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_consent_manager/act_consent_manager.dart';
import 'package:equatable/equatable.dart';

/// Model to store the consent options of a given enum [T] that implements the
/// [MixinConsentOptions] mixin.
///
/// The model is immutable: it keeps an unmodifiable copy of the options it is built from, and the
/// methods which change an option, like [copyWithOptionState], return a new model. Two models are
/// equal when they hold the same state for the same options.
class ConsentOptionsModel<T extends MixinConsentOptions> extends Equatable {
  /// Map of [ConsentStateEnum] values for each option of the consent.
  final Map<T, ConsentStateEnum> _optionMap;

  /// Get the [_optionMap].
  ///
  /// The map is unmodifiable.
  Map<T, ConsentStateEnum> get optionMap => _optionMap;

  /// Check if the consent is accepted, i.e. are all options either accepted or optional ?
  bool get isAccepted =>
      _optionMap.entries.every((entry) => (entry.value.isAccepted || entry.key.isOptional));

  /// Class constructor
  ///
  /// The [options] are copied: changing the given map afterwards doesn't change the model.
  ConsentOptionsModel({required Map<T, ConsentStateEnum> options})
    : _optionMap = Map.unmodifiable(options);

  /// Class constructor which copies a [ConsentOptionsModel].
  ConsentOptionsModel.copy(ConsentOptionsModel<T> options) : _optionMap = options._optionMap;

  /// Class constructor which init the option map with the given [keys] to the given [state].
  ConsentOptionsModel.fromKeys(List<T> keys, ConsentStateEnum state)
    : _optionMap = Map.unmodifiable({for (var key in keys) key: state});

  /// Get the [ConsentStateEnum] value of a given [option] or [ConsentStateEnum.unknown] when
  /// [option] is not yet in [_optionMap].
  ConsentStateEnum getOptionState(T option) => _optionMap[option] ?? ConsentStateEnum.unknown;

  /// Merge the current consent options with another one. If an option present in [options] is not
  /// present in the current consent options, it will be ignored.
  ConsentOptionsModel<T> merge({required ConsentOptionsModel options}) {
    final values = <T, ConsentStateEnum>{};

    for (final key in _optionMap.keys) {
      values[key] = options._optionMap[key] ?? _optionMap[key]!;
    }

    return ConsentOptionsModel(options: values);
  }

  /// Create a copy of the current consent options where the [ConsentStateEnum] value of the given
  /// [option] is [state].
  ///
  /// The current consent options are not changed: use the returned model.
  ConsentOptionsModel<T> copyWithOptionState(T option, ConsentStateEnum state) =>
      ConsentOptionsModel(options: {..._optionMap, option: state});

  /// Class properties
  ///
  /// [Equatable] compares the content of the map, not its reference.
  @override
  List<Object> get props => [_optionMap];
}
