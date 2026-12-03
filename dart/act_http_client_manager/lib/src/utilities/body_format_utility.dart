// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:convert';
import 'dart:typed_data';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_http_client_manager/src/models/converted_body.dart';
import 'package:act_http_client_manager/src/models/request_param.dart';
import 'package:act_http_client_manager/src/models/request_response.dart';
import 'package:act_http_client_manager/src/types/http_mime_types_client_ext.dart';
import 'package:act_http_client_manager/src/types/request_status.dart';
import 'package:act_http_core/act_http_core.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:http/http.dart';

/// Contains useful methods to format and cast the request or response body
sealed class BodyFormatUtility {
  /// Format a [BaseRequest] from a [RequestParam] and [Uri] given
  static BaseRequest? formatRequest({
    required RequestParam requestParam,
    required LogsHelper logsHelper,
    required Uri urlToRequest,
  }) {
    final convertedBody = _convertRequestBody(requestParam: requestParam, logsHelper: logsHelper);

    if (convertedBody == null) {
      return null;
    }

    final request = _createAndFormatRequest(
      convertedBody: convertedBody,
      httpMethod: requestParam.httpMethod,
      urlToRequest: urlToRequest,
      encoding: requestParam.encoding,
      logsHelper: logsHelper,
    );

    if (request == null) {
      return null;
    }

    request.headers.addAll(requestParam.headers);

    // We had guessed the body content type and we set it in the request.
    //
    // The http library gives the request a content type of its own as soon as a body is written in
    // it, therefore we can't look at the request to know whether the caller asked for one: we look
    // at the headers it gave us. The charset the library added is kept, because it says how the
    // body we are about to send has been encoded.
    if (convertedBody.contentType != HttpMimeTypes.empty &&
        _findContentType(requestParam.headers) == null) {
      logsHelper.d(
        "We had guessed the content type: ${convertedBody.contentType.stringValue}, and "
        "we set it in the request header",
      );

      final writtenType = request.headers[HeaderConstants.contentTypeHeaderKey];
      final charset = (writtenType == null)
          ? null
          : MediaType.parse(writtenType).parameters[HeaderConstants.charsetKey];

      request.headers[HeaderConstants.contentTypeHeaderKey] = convertedBody.contentType
          .toMediaType(parameters: {HeaderConstants.charsetKey: ?charset})
          .toString();
    }

    return request;
  }

  /// Tries to guess the body type based on its runtime type
  /// Returns null if the body type is not recognized
  // The body is of unknown type that's why is of dynamic type
  // ignore: avoid_annotating_with_dynamic
  static HttpBodyTypes? tryToGuessBodyType(dynamic body) {
    // We use a for and a switch to be sure we receive an error if we add a new type and don't
    // handle it here
    for (final value in HttpBodyTypes.values) {
      switch (value) {
        case HttpBodyTypes.none:
          if (body == null) {
            return HttpBodyTypes.none;
          }
          break;
        case HttpBodyTypes.string:
          if (body is String) {
            return HttpBodyTypes.string;
          }
          break;
        case HttpBodyTypes.binary:
          if (body is Uint8List || body is List<int>) {
            return HttpBodyTypes.binary;
          }
          break;
        case HttpBodyTypes.mapStringString:
          if (body is Map<String, String>) {
            return HttpBodyTypes.mapStringString;
          }
          break;
        case HttpBodyTypes.json:
          if (body is Map<String, dynamic>) {
            return HttpBodyTypes.json;
          }

          // A list of files is a list of values, and it is the files which are meant, so we leave
          // it to the type below
          if (body is List<dynamic> && !_areAllFiles(body)) {
            return HttpBodyTypes.json;
          }
          break;
        case HttpBodyTypes.files:
          if (body is MultipartFile) {
            return HttpBodyTypes.files;
          }

          if (body is List<dynamic> && _areAllFiles(body)) {
            return HttpBodyTypes.files;
          }
          break;
      }
    }

    return null;
  }

  /// Format a response [RequestResponse] from a [Response] received and the request [RequestParam]
  /// info
  static RequestResponse<ParsedBody> formatResponse<ParsedBody, RespBody>({
    required RequestParam requestParam,
    required Response responseReceived,
    required Uri urlToRequest,
    required ParsedBody? Function(RespBody body)? parseRespBody,
    required LogsHelper logsHelper,
  }) {
    if (responseReceived.statusCode < ServerResponseStatus.ok.httpStatus! ||
        responseReceived.statusCode >= ServerResponseStatus.multipleChoices.httpStatus!) {
      logsHelper.t(
        "The response received isn't ok, http status: ${responseReceived.statusCode}, "
        "reason phrase: ${responseReceived.reasonPhrase}",
      );

      if (requestParam.httpMethod != HttpMethods.head) {
        try {
          logsHelper.d("The response received: ${responseReceived.body}");
        } catch (error) {
          // Nothing to do
        }
      }

      var result = RequestStatus.globalError;

      if (responseReceived.statusCode == ServerResponseStatus.unauthorized.httpStatus!) {
        result = RequestStatus.loginError;
      } else if (responseReceived.statusCode == ServerResponseStatus.forbidden.httpStatus!) {
        result = RequestStatus.forbiddenError;
      }

      return RequestResponse<ParsedBody>(status: result, response: responseReceived);
    }

    final result = _parseResponseBody<RespBody>(
      requestParam: requestParam,
      responseReceived: responseReceived,
      logsHelper: logsHelper,
    );

    var finalResult = RequestStatus.ok;

    if (result.isError) {
      logsHelper.w(
        "An error occurred when trying to parse body from response of request: "
        "$urlToRequest",
      );
      finalResult = RequestStatus.globalError;
    }

    ParsedBody? parsedBody;
    final resultBody = result.value;
    if (resultBody != null) {
      if (parseRespBody != null) {
        parsedBody = parseRespBody(resultBody as RespBody);
      } else if (resultBody is ParsedBody) {
        parsedBody = resultBody as ParsedBody;
      } else {
        logsHelper.w(
          "The received body type: $RespBody, hasn't the same type as the parsed body: "
          "$ParsedBody, but you haven't set a parse method (and the body isn't null)",
        );
        finalResult = RequestStatus.globalError;
      }
    }

    return RequestResponse<ParsedBody>(
      status: finalResult,
      response: responseReceived,
      value: parsedBody,
    );
  }

  /// Returns the content type contained in the [headers] given, whatever the case it is written
  /// with, or null if there is none
  static String? _findContentType(Map<String, String> headers) {
    final contentTypeKey = HeaderConstants.contentTypeHeaderKey.toLowerCase();

    for (final header in headers.entries) {
      if (header.key.toLowerCase() == contentTypeKey) {
        return header.value;
      }
    }

    return null;
  }

  /// Returns true if the [body] given contains at least one element and if all of them are files
  static bool _areAllFiles(List<dynamic> body) =>
      body.isNotEmpty && body.every((element) => element is MultipartFile);

  /// The methods parses the body given and parse it to manageable type for the external http lib
  ///
  /// Also returns the mime type linked to body converted
  static ConvertedBody? _convertRequestBody({
    required RequestParam requestParam,
    required LogsHelper logsHelper,
  }) {
    final requestBody = requestParam.body;
    var requestMimeType = requestParam.requestMimeType;

    if (requestMimeType == null) {
      final bodyType = tryToGuessBodyType(requestBody);
      if (bodyType == null) {
        logsHelper.w(
          "We can't guess the body type for the given body, the type is: "
          "${requestBody.runtimeType} and it's unknown",
        );
        return null;
      }

      requestMimeType = HttpMimeTypes.getDefaultValueByBodyType(bodyType);
    }

    return _tryToConvertRequestBodyFromMimeType(
      requestMimeType: requestMimeType,
      body: requestBody,
      logsHelper: logsHelper,
    );
  }

  /// Try to convert the request body from the given mime type
  ///
  /// Returns `null` if the body type is not valid for the given mime type
  static ConvertedBody? _tryToConvertRequestBodyFromMimeType({
    required HttpMimeTypes requestMimeType,
    // We can't avoid dynamic here because we want to accept any type of body
    // ignore: avoid_annotating_with_dynamic
    required dynamic body,
    required LogsHelper logsHelper,
  }) {
    var requestBody = body;

    // In the switch we only manage the validation of the body type and conversion if needed
    switch (requestMimeType) {
      case HttpMimeTypes.empty:
        // Nothing to send; we set body to null in order to avoid any problems
        requestBody = null;
        break;

      case HttpMimeTypes.multipartFormData:
        if (requestBody is MultipartFile) {
          // We convert it to a list
          requestBody = [requestBody];
          break;
        }

        if (requestBody is List<dynamic> && _areAllFiles(requestBody)) {
          // Nothing to do
          break;
        }

        logsHelper.w(
          "We expect to have a MultipartFile or List<MultipartFile> body for the "
          "request $requestMimeType MIME type",
        );
        return null;
      case HttpMimeTypes.applicationOctetStream:
      case HttpMimeTypes.gzip:
      case HttpMimeTypes.zip:
      case HttpMimeTypes.csvText:
        if (requestBody is! Uint8List && requestBody is! List<int>) {
          logsHelper.w(
            "We expect to have an Uint8List or List<int> body for the request "
            "$requestMimeType MIME type",
          );
          return null;
        }

        if (requestBody is List<int>) {
          requestBody = Uint8List.fromList(requestBody);
        }
        break;

      case HttpMimeTypes.formUrlEncoded:
        if (requestBody is! Map<String, String>) {
          logsHelper.w(
            "We expect to have a Map<String, String> body for the request $requestMimeType MIME "
            "type",
          );
          return null;
        }
        break;

      case HttpMimeTypes.plainText:
        if (requestBody is! String) {
          logsHelper.w(
            "We expect to have a String body for the request $requestMimeType MIME type",
          );
          return null;
        }
        break;

      case HttpMimeTypes.json:
        if (requestBody is! Map<String, dynamic> &&
            requestBody is! List<dynamic> &&
            requestBody is! String) {
          logsHelper.w(
            "We expect to have a String, Map<String, dynamic> or List<dynamic> body for the "
            "request $requestMimeType MIME type",
          );
          return null;
        }

        var anErrorOccurred = false;
        if (requestBody is String) {
          // We try to decode it to verify if the JSON is valid
          try {
            jsonDecode(requestBody);
          } catch (error) {
            logsHelper.w(
              "We expect to have a valid JSON String body for the request $requestMimeType MIME "
              "type, error when decoding: $error",
            );
            anErrorOccurred = true;
          }
        } else {
          try {
            requestBody = jsonEncode(requestBody);
          } catch (error) {
            logsHelper.w(
              "We expect to have a valid JSON body for the request $requestMimeType MIME "
              "type, error when encoding: $error",
            );
            anErrorOccurred = true;
          }
        }

        if (anErrorOccurred) {
          return null;
        }
        break;
    }

    return ConvertedBody(body: requestBody, contentType: requestMimeType);
  }

  /// Parse and cast the response body of [Response] to the expected body type
  ///
  /// Returns a success with a null value if no body is expected or if the response has no content
  /// type. Returns an error if the body can't be parsed or cast to the expected type.
  static ResultWithBoolStatus<Body> _parseResponseBody<Body>({
    required RequestParam requestParam,
    required Response responseReceived,
    required LogsHelper logsHelper,
  }) {
    var responseType = requestParam.expectedMimeType ?? HttpMimeTypes.empty;

    if (!responseReceived.headers.containsKey(HeaderConstants.contentTypeHeaderKey) &&
        !responseReceived.headers.containsKey(HeaderConstants.contentTypeHeaderKey.toLowerCase())) {
      // There is no content type
      responseType = HttpMimeTypes.empty;
    }

    Body? body;

    if (responseType == HttpMimeTypes.empty) {
      // Nothing to do
      return const ResultWithBoolStatus(status: BoolResultStatus.success);
    }

    try {
      switch (responseType) {
        case HttpMimeTypes.json:
          body = jsonDecode(responseReceived.body) as Body;
          break;

        case HttpMimeTypes.formUrlEncoded:
          body = Uri.splitQueryString(responseReceived.body) as Body;
          break;

        case HttpMimeTypes.multipartFormData:
        case HttpMimeTypes.applicationOctetStream:
        case HttpMimeTypes.gzip:
        case HttpMimeTypes.zip:
        case HttpMimeTypes.csvText:
          body = responseReceived.bodyBytes as Body;
          break;

        case HttpMimeTypes.plainText:
          body = responseReceived.body as Body;
          break;

        case HttpMimeTypes.empty:
          // Already managed in previous test
          break;
      }
    } catch (error) {
      logsHelper.w(
        "An error occurred when tried to parse the body of a response received, from "
        "type: $responseType, error: $error",
      );
    }

    if (body == null) {
      return const ResultWithBoolStatus(status: BoolResultStatus.error);
    }

    return ResultWithBoolStatus(status: BoolResultStatus.success, value: body);
  }

  /// Create and format a [BaseRequest] from the converted body, http method and url given
  ///
  /// The [encoding] given, if any, is the one used to write the body in the request, except for a
  /// multipart request which has none.
  ///
  /// Returns `null` if the [encoding] can't encode the body
  static BaseRequest? _createAndFormatRequest({
    required ConvertedBody convertedBody,
    required HttpMethods httpMethod,
    required Uri urlToRequest,
    required Encoding? encoding,
    required LogsHelper logsHelper,
  }) {
    BaseRequest? request;

    final contentType = convertedBody.contentType;
    if (contentType == HttpMimeTypes.multipartFormData) {
      final tmpMultiRequest = MultipartRequest(httpMethod.stringValue, urlToRequest);
      tmpMultiRequest.files.addAll(convertedBody.body! as List<MultipartFile>);
      request = tmpMultiRequest;
    } else {
      final tmpRequest = Request(httpMethod.stringValue, urlToRequest);

      // The encoding has to be set before the body, which is encoded when it is written
      if (encoding != null) {
        tmpRequest.encoding = encoding;
      }

      // The casts stay out of the try: a body of the wrong type is a development mistake, which
      // has to throw. Only writing a text body encodes it, and so can fail.
      void Function()? writeEncodedBody;
      switch (contentType) {
        case HttpMimeTypes.json:
        case HttpMimeTypes.plainText:
          final text = convertedBody.body! as String;
          writeEncodedBody = () => tmpRequest.body = text;
          break;
        case HttpMimeTypes.applicationOctetStream:
        case HttpMimeTypes.gzip:
        case HttpMimeTypes.zip:
        case HttpMimeTypes.csvText:
          tmpRequest.bodyBytes = convertedBody.body! as Uint8List;
          break;
        case HttpMimeTypes.formUrlEncoded:
          final fields = convertedBody.body! as Map<String, String>;
          writeEncodedBody = () => tmpRequest.bodyFields = fields;
          break;
        case HttpMimeTypes.empty:
          // Nothing to do
          break;
        case HttpMimeTypes.multipartFormData:
          // Already managed
          break;
      }

      try {
        writeEncodedBody?.call();
        request = tmpRequest;
      } catch (error) {
        logsHelper.w(
          "We can't write the body in the request with the encoding ${encoding?.name}, "
          "error: $error",
        );
      }
    }

    return request;
  }
}
