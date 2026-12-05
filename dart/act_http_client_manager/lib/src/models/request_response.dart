// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_http_client_manager/src/types/request_status.dart';
import 'package:http/http.dart';

/// This is the request response
///
/// The [value] is the body contained in the response received. It is null when the request is an
/// error, or when the response has no body.
class RequestResponse<Body> extends ResultWithStatus<RequestStatus, Body> {
  /// The response received from the third server
  final Response? response;

  /// Class constructor
  const RequestResponse({required super.status, this.response, super.value});

  /// Class properties
  @override
  List<Object?> get props => [...super.props, response];
}
