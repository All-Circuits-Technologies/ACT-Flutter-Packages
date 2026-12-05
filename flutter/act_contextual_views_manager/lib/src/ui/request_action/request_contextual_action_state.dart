// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_flutter_utility/act_flutter_utility.dart';

/// State of the request ui page
class RequestContextualActionState extends BlocStateForMixin<RequestContextualActionState> {
  /// True if the user is ok with what we request him
  final bool isOk;

  /// True if we are currently requesting the user
  final bool loading;

  /// True if the view has ended, which means the method to call when the process is ended has
  /// already been called
  final bool isEnded;

  /// Class constructor
  const RequestContextualActionState({
    required this.isOk,
    required this.loading,
    required this.isEnded,
  }) : super();

  /// Init class constructor
  const RequestContextualActionState.init({required this.isOk})
    : loading = true,
      isEnded = false,
      super();

  /// {@macro act_flutter_utility.BlocStateForMixin.copyWith}
  @override
  RequestContextualActionState copyWith({bool? isOk, bool? loading, bool? isEnded}) =>
      RequestContextualActionState(
        isOk: isOk ?? this.isOk,
        loading: loading ?? this.loading,
        isEnded: isEnded ?? this.isEnded,
      );

  /// Copy the current state and update the loading value
  RequestContextualActionState copyWithLoadingState({required bool loading}) =>
      copyWith(loading: loading);

  /// Copy the current state and update the result value, the loading value is unchanged
  RequestContextualActionState copyWithResultState({required bool isOk}) => copyWith(isOk: isOk);

  /// Copy the current state to the state where the user has answered: the result value is updated
  /// and we aren't loading anymore
  RequestContextualActionState copyToAnsweredState({required bool isOk}) =>
      copyWith(isOk: isOk, loading: false);

  /// Copy the current state to the state where the view has ended
  RequestContextualActionState copyToEndedState() => copyWith(isEnded: true);

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [...super.props, isOk, loading, isEnded];
}
