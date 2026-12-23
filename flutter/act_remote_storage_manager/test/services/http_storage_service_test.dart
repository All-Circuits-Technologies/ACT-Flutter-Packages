// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';
import 'dart:io';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_remote_storage_manager/act_remote_storage_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(FakeGlobalManager.install);

  /// Builds a service which serves the files of [root].
  Future<HttpStorageService> aService(String root) async {
    final service = HttpStorageService(httpRoot: Uri.parse(root));
    await service.initLifeCycle();

    return service;
  }

  group("HttpStorageService.getDownloadUrl", () {
    test("builds the url of a file under the root of the server", () async {
      final service = await aService("https://files.example/root");

      final urlResult = await service.getDownloadUrl("a/file.txt");
      expect(
        urlResult,
        const ResultWithStatus<StorageRequestResult, String>(
          status: StorageRequestResult.ok,
          value: "https://files.example/root/a/file.txt",
        ),
      );
    });

    test("builds the url of a file whose identifier starts with a separator", () async {
      final service = await aService("https://files.example/root");

      final urlResult = await service.getDownloadUrl("/a/file.txt");
      expect(urlResult.value, "https://files.example/root/a/file.txt");
    });

    test("accepts a root which already ends with a separator", () async {
      final service = await aService("https://files.example/root/");

      final urlResult = await service.getDownloadUrl("a/file.txt");
      expect(urlResult.value, "https://files.example/root/a/file.txt");
    });

    test("refuses a file which would climb out of the root of the server", () async {
      final service = await aService("https://files.example/root");

      final urlResult = await service.getDownloadUrl("../elsewhere/file.txt");
      expect(
        urlResult,
        const ResultWithStatus<StorageRequestResult, String>(
          status: StorageRequestResult.genericError,
        ),
      );
    });

    test("refuses a file which is the root itself", () async {
      final service = await aService("https://files.example/root");

      final urlResult = await service.getDownloadUrl("");
      expect(urlResult.value, isNull);
    });
  });

  group("HttpStorageService.getFile", () {
    late HttpServer server;
    late Directory directory;

    setUp(() async {
      // Flutter tests refuse the real network by default
      HttpOverrides.global = null;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      directory = await Directory.systemTemp.createTemp("http_storage_service_test");
    });

    tearDown(() async {
      await server.close(force: true);
      await directory.delete(recursive: true);
    });

    test("downloads the file and gives it back", () async {
      unawaited(
        server.forEach((request) async {
          request.response.write("some content");
          await request.response.close();
        }),
      );
      final service = await aService("http://localhost:${server.port}/root");

      final answer = await service.getFile("a/file.txt", directory: directory);

      expect(answer.status, StorageRequestResult.ok);
      expect(answer.value?.readAsStringSync(), "some content");
    });

    test("gives an io error when the connection drops while downloading", () async {
      unawaited(
        server.forEach((request) async {
          // Announces more bytes than sent, then drops the connection
          final socket = await request.response.detachSocket(writeHeaders: false);
          socket.write("HTTP/1.1 200 OK\r\nContent-Length: 100\r\n\r\nsome");
          await socket.flush();
          socket.destroy();
        }),
      );
      final service = await aService("http://localhost:${server.port}/root");
      final progress = <TransferStatus>[];

      final answer = await service.getFile(
        "a/file.txt",
        directory: directory,
        onProgress: (transfer) => progress.add(transfer.transferStatus),
      );

      expect(answer.status, StorageRequestResult.ioError);
      expect(answer.value, isNull);
      expect(progress.last, TransferStatus.failure);
    });

    test("gives a generic error when the server answers an error", () async {
      unawaited(
        server.forEach((request) async {
          request.response.statusCode = HttpStatus.internalServerError;
          await request.response.close();
        }),
      );
      final service = await aService("http://localhost:${server.port}/root");

      final answer = await service.getFile("a/file.txt", directory: directory);

      expect(answer.status, StorageRequestResult.genericError);
      expect(answer.value, isNull);
    });
  });

  group("HttpStorageService.listFiles", () {
    test("refuses to list the files, which the protocol cannot do", () async {
      final service = await aService("https://files.example/root");

      expect(() => service.listFiles("a/path"), throwsUnsupportedError);
    });
  });

  group("HttpStorageService.headers", () {
    test("sends no header unless the application gives some", () async {
      final service = await aService("https://files.example/root");
      expect(service.headers, isNull);
    });

    test("sends the headers the application gives", () async {
      final service = HttpStorageService(
        httpRoot: Uri.parse("https://files.example/root"),
        headers: const {"Authorization": "Bearer aToken"},
      );
      await service.initLifeCycle();

      expect(service.headers, const {"Authorization": "Bearer aToken"});
    });
  });
}
