// SPDX-FileCopyrightText: 2024 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_amplify_api/src/mixins/mixin_amplify_api_config.dart';
import 'package:act_amplify_api/src/types/amplify_api_status.dart';
import 'package:act_amplify_core/act_amplify_core.dart';
import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:amplify_api/amplify_api.dart';
import 'package:amplify_flutter/amplify_flutter.dart';

/// This service manages the API part of Amplify
class AmplifyApiService<C extends MixinAmplifyApiConfig> extends AbsAmplifyService {
  /// Logs category for the amplify api service
  static const _loggerCategory = "api";

  /// This optional set contains types of all known exceptions which should trigger an event
  /// in [authFailuresStream] stream.
  ///
  /// If null, [authFailuresStream] will not receive any events.
  final Set<Type>? nonTransientAuthFailureTypes;

  /// The service logs helper
  late final LogsHelper _logsHelper;

  /// This contains the list of all the subscriptions done in the service
  final List<StreamSubscription> _apiStreamSubs;

  /// This is the controller by which authentication failures events are announced.
  ///
  /// See [nonTransientAuthFailureTypes].
  /// Note: we chosen to implement it on API service, not on S3 service, therefore not in common
  /// abstract superclass.
  final StreamController<Exception> _authFailureCtrl;

  /// Subscribe to this stream if you want to receive non-transient authentication failure events.
  ///
  /// Note that this stream requires a not null and not empty [nonTransientAuthFailureTypes].
  ///
  /// You may want to join a sign in page or the like in such case.
  Stream<Exception> get authFailuresStream => _authFailureCtrl.stream;

  /// Class constructor
  AmplifyApiService({this.nonTransientAuthFailureTypes})
    : _apiStreamSubs = [],
      _authFailureCtrl = StreamController<Exception>.broadcast(),
      super();

  /// Get the list of the linked Amplify plugin needed by the service
  @override
  Future<List<AmplifyPluginInterface>> getLinkedPluginsList() async => [AmplifyAPI()];

  /// Update the amplify config before it's parsed and read by Amplify
  @override
  Future<AmplifyConfig?> updateAmplifyConfig(AmplifyConfig config) async {
    final apiConfig = globalGetIt().get<C>().amplifyApiConfig.load();

    if (apiConfig == null) {
      // Nothing to do
      return config;
    }

    return config.copyWith(api: apiConfig);
  }

  /// Init the api service
  @override
  Future<void> initLifeCycle({LogsHelper? parentLogsHelper}) async {
    await super.initLifeCycle();
    _logsHelper = AbsAmplifyService.createLogsHelper(
      logCategory: _loggerCategory,
      parentLogsHelper: parentLogsHelper,
    );

    // Listen on Amplify Auth Hub event to get the known information
    _apiStreamSubs.add(
      Amplify.Hub.listen<ApiHubEventPayload, ApiHubEvent>(HubChannel.Api, _onApiEvent),
    );
  }

  /// Request the server by using the HTTP get method
  ///
  /// The server URL is defined in the Amplify configuration file, the path given is relative to
  /// this server URL
  ///
  /// {@template act_amplify_api.AmplifyApiService.result}
  /// The value is the response of the server, when there is one: on success, and on an
  /// [AmplifyApiStatus.httpError], where it carries the status the server refused the request
  /// with. It is `null` for the other errors, as no response is available. The status is an error
  /// when the request failed, whatever the cause; the failure is logged.
  /// {@endtemplate}
  Future<ResultWithStatus<AmplifyApiStatus, AWSHttpResponse>> get(
    String path, {
    Map<String, String>? headers,
    Map<String, String>? queryParameters,
    String? apiName,
  }) async => _callHttpMethod(
    Amplify.API.get,
    path,
    headers: headers,
    queryParameters: queryParameters,
    apiName: apiName,
  );

  /// Request the server by using the HTTP head method
  ///
  /// The server URL is defined in the Amplify configuration file, the path given is relative to
  /// this server URL
  ///
  /// {@macro act_amplify_api.AmplifyApiService.result}
  Future<ResultWithStatus<AmplifyApiStatus, AWSHttpResponse>> head(
    String path, {
    Map<String, String>? headers,
    Map<String, String>? queryParameters,
    String? apiName,
  }) async => _callHttpMethod(
    Amplify.API.head,
    path,
    headers: headers,
    queryParameters: queryParameters,
    apiName: apiName,
  );

  /// Request the server by using the HTTP put method
  ///
  /// The server URL is defined in the Amplify configuration file, the path given is relative to
  /// this server URL
  ///
  /// {@macro act_amplify_api.AmplifyApiService.result}
  Future<ResultWithStatus<AmplifyApiStatus, AWSHttpResponse>> put(
    String path, {
    Map<String, String>? headers,
    HttpPayload? body,
    Map<String, String>? queryParameters,
    String? apiName,
  }) async => _callHttpMethodWithBody(
    Amplify.API.put,
    path,
    headers: headers,
    body: body,
    queryParameters: queryParameters,
    apiName: apiName,
  );

  /// Request the server by using the HTTP post method
  ///
  /// The server URL is defined in the Amplify configuration file, the path given is relative to
  /// this server URL
  ///
  /// {@macro act_amplify_api.AmplifyApiService.result}
  Future<ResultWithStatus<AmplifyApiStatus, AWSHttpResponse>> post(
    String path, {
    Map<String, String>? headers,
    HttpPayload? body,
    Map<String, String>? queryParameters,
    String? apiName,
  }) async => _callHttpMethodWithBody(
    Amplify.API.post,
    path,
    headers: headers,
    body: body,
    queryParameters: queryParameters,
    apiName: apiName,
  );

  /// Request the server by using the HTTP delete method
  ///
  /// The server URL is defined in the Amplify configuration file, the path given is relative to
  /// this server URL
  ///
  /// {@macro act_amplify_api.AmplifyApiService.result}
  Future<ResultWithStatus<AmplifyApiStatus, AWSHttpResponse>> delete(
    String path, {
    Map<String, String>? headers,
    HttpPayload? body,
    Map<String, String>? queryParameters,
    String? apiName,
  }) async => _callHttpMethodWithBody(
    Amplify.API.delete,
    path,
    headers: headers,
    body: body,
    queryParameters: queryParameters,
    apiName: apiName,
  );

  /// Request the server by using the given [methodToCall], the method to call has no body to send
  /// to the server in its request.
  ///
  /// The server URL is defined in the Amplify configuration file, the path given is relative to
  /// this server URL
  Future<ResultWithStatus<AmplifyApiStatus, AWSHttpResponse>> _callHttpMethod(
    RestOperation Function(
      String path, {
      Map<String, String>? headers,
      Map<String, String>? queryParameters,
      String? apiName,
    })
    methodToCall,
    String path, {
    Map<String, String>? headers,
    Map<String, String>? queryParameters,
    String? apiName,
  }) async => _callHttpMethodWithBody(
    (path, {apiName, body, headers, queryParameters}) =>
        methodToCall(path, apiName: apiName, headers: headers, queryParameters: queryParameters),
    path,
    headers: headers,
    queryParameters: queryParameters,
    apiName: apiName,
  );

  /// Request the server by using the given [methodToCall], the method to call has a body to send
  /// to the server in its request.
  ///
  /// The server URL is defined in the Amplify configuration file, the path given is relative to
  /// this server URL
  Future<ResultWithStatus<AmplifyApiStatus, AWSHttpResponse>> _callHttpMethodWithBody(
    RestOperation Function(
      String path, {
      Map<String, String>? headers,
      HttpPayload? body,
      Map<String, String>? queryParameters,
      String? apiName,
    })
    methodToCall,
    String path, {
    Map<String, String>? headers,
    HttpPayload? body,
    Map<String, String>? queryParameters,
    String? apiName,
  }) async {
    AWSHttpResponse? response;
    var status = AmplifyApiStatus.ok;
    try {
      final restOperation = methodToCall(
        path,
        headers: headers,
        body: body,
        queryParameters: queryParameters,
        apiName: apiName,
      );
      response = await restOperation.response;
      if (!_isSuccessStatusCode(response.statusCode)) {
        _logsHelper.e("The call of: $path was refused with the status: ${response.statusCode}");
        status = AmplifyApiStatus.httpError;
      }
    } catch (error) {
      _logsHelper.e("An error occurred with the call of: $path, error: $error");
      if (error is Exception) {
        _parseException(error);
      }

      status = _getStatusFromError(error);
      if (error is HttpStatusException) {
        response = error.response;
      }
    }

    return ResultWithStatus(status: status, value: response);
  }

  /// Get if the HTTP [statusCode] is one of the 2xx family
  bool _isSuccessStatusCode(int statusCode) => statusCode >= 200 && statusCode < 300;

  /// Get the [AmplifyApiStatus] which matches the [error] thrown by Amplify
  AmplifyApiStatus _getStatusFromError(Object error) {
    if (error is HttpStatusException) {
      return AmplifyApiStatus.httpError;
    }

    if (error is NetworkException || error is TimeoutException) {
      return AmplifyApiStatus.networkError;
    }

    if (error is AuthException) {
      return AmplifyApiStatus.authError;
    }

    return AmplifyApiStatus.genericError;
  }

  /// React upon few Amplify query exceptions to catch severe authentication issues
  void _parseException(Exception exception) {
    if (nonTransientAuthFailureTypes?.contains(exception.runtimeType) ?? false) {
      _authFailureCtrl.add(exception);
    }
  }

  /// Called when an event occurred in the Amplify API Hub event
  void _onApiEvent(ApiHubEvent event) {
    _logsHelper.d("API Event: $event");
  }

  /// Dispose the service
  @override
  Future<void> disposeLifeCycle() async {
    final futuresList = <Future>[_authFailureCtrl.close()];

    for (final sub in _apiStreamSubs) {
      futuresList.add(sub.cancel());
    }

    await Future.wait(futuresList);

    await super.disposeLifeCycle();
  }
}
