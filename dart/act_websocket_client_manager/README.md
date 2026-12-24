<!--
SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>

SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1
-->

# ACT WebSocket client Manager <!-- omit from toc -->

## Table of contents

- [Table of contents](#table-of-contents)
- [Presentation](#presentation)
- [Architecture](#architecture)
  - [The three states of the connection](#the-three-states-of-the-connection)
  - [Connecting again by itself](#connecting-again-by-itself)
  - [Reading the messages](#reading-the-messages)
  - [Talking to several servers](#talking-to-several-servers)
  - [Where the configuration comes from](#where-the-configuration-comes-from)
  - [Proving who connects](#proving-who-connects)
- [How to use](#how-to-use)
  - [Installation](#installation)
  - [Register the manager](#register-the-manager)
  - [Give the configuration without a configuration manager](#give-the-configuration-without-a-configuration-manager)
  - [Authenticate the connection](#authenticate-the-connection)
  - [Connect to a server which expects something else](#connect-to-a-server-which-expects-something-else)
  - [Read the events of the server](#read-the-events-of-the-server)
- [Configuration](#configuration)
- [Testing](#testing)

## Presentation

This package holds the WebSocket an application keeps open with a server: it opens it, tells the
application what goes over it, sends what the application asks, and opens it again when it drops.

It decides nothing about what the messages mean. An application which sends and reads plain text
reads the stream of the manager; one which speaks in events writes a parser.

## Architecture

### The three states of the connection

The connection is `disconnected`, `connecting` or `connected`, and the manager tells the
application about every change on a stream of its own.

Only one attempt runs at a time: the calls which ask to connect, to send or to close wait for one
another, so a manager never opens two sockets nor closes one which is being opened. A manager
which is already connected and is asked to connect says it is, and opens nothing.

An attempt has a limited time to succeed, since the other calls wait for it. This time covers all
the attempt does, the reading of a token included. When the server answers after it, the manager
closes the socket the server opened.

Closing the WebSocket is the application saying it is done: the socket is closed, the automatic
reconnection stops, and nothing is sent afterwards. The application can still ask to connect
again.

### Connecting again by itself

When the socket drops - because the server went away, because the network did, or because the
first attempt never succeeded - the manager waits and tries again, for as long as the connection
is not back. The wait grows from the initial duration towards the maximum one, so a server which
is down is not asked again every few milliseconds.

An application which does not want that says so, in its configuration or when it asks to connect.

```mermaid
stateDiagram-v2
    [*] --> disconnected
    disconnected --> connecting: tryToConnect()
    connecting --> connected: the server answered
    connecting --> disconnected: the attempt failed
    connected --> disconnected: the socket dropped
    disconnected --> connecting: the wait ran out
```

### Reading the messages

Every message the server sends reaches the application twice: through the parsers the application
registered, and on the stream of received messages. The parsers are handed the message first, so a
page which reads the stream sees a state the parsers already brought up to date.

`AbsWsEventMsgParser` is the parser of a server which speaks in events: a message is a json object
which names an event and carries its data, and the parser hands the data to whoever registered for
that event. A message which is not json, whose event the application does not know, or which
carries no data, is dropped and said so in the logs. The two keys are the usual `event` and `data`
unless the server names them otherwise.

### Talking to several servers

An application which talks to a second server registers a second manager, derived from
`AbsWebsocketClientManager` and built by a builder derived from `AbsWebsocketClientBuilder`. Each
one has its own configuration.

### Where the configuration comes from

The manager asks for its `WsClientManagerConfig` once, when it is initialized.
`AbsWebsocketClientManager` leaves the application to give it:

- `MixinFromConfigWsClientManager` reads it from a configuration manager which has
  `MixinWebsocketClientConfig`. `WebsocketClientManager` is the ready-made manager which does so,
- an application whose server is not named by its configuration files overrides `getConfig`, and
  needs neither of the two mixins.

### Proving who connects

A server may ask for a token before it accepts the connection. The manager sends it in the opening
handshake, which is an HTTP request, the way an HTTP client does: in an `Authorization: Bearer`
header. The token is read at each attempt, so a reconnection uses the token which is valid by then.

A browser lets no application choose the headers of the handshake. There, the manager carries the
token in the sub protocols, which is what `WsTokenProtocolUtility` of
[act_websocket_core](../act_websocket_core/README.md#the-token-of-the-opening-handshake) writes and
what [act_websocket_server_manager](../act_websocket_server_manager/README.md#knowing-who-connects)
reads. The application writes nothing for that.

```mermaid
flowchart LR
    token["getToken()"] -->|"where headers can be sent"| headers["getTokenHeaders()"]
    token -->|"in a browser"| protocols["getTokenProtocols()"]
    headers --> header["Authorization header"]
    protocols --> sub["Sec-WebSocket-Protocol header"]
```

Without a token, the attempt fails without reaching the server, and the automatic reconnection goes
on.

## How to use

### Installation

Add the package to the `dependencies` of the application:

```yaml
dependencies:
  act_websocket_client_manager:
    path: ../../dart/act_websocket_client_manager
```

### Register the manager

The configuration of the application takes `MixinWebsocketClientConfig`, then the manager is
registered in `registerManagers` of the [global manager of the application](../../flutter/act_global_manager/README.md#write-the-global-manager-of-the-application):

```dart
registerManagerAsync(WebsocketClientDerivedBuilder<AppConfigManager>());
```

The builder depends on the logger manager and on the configuration manager it is given (here
`AppConfigManager`), which the manager reads when it is initialized.

An application which wants its own parsers or its own protocols overrides the configuration of the
manager:

```dart
class MyWsManager extends WebsocketClientManager {
  MyWsManager() : super(configGetter: globalGetIt().get<AppConfigManager>);

  @override
  Future<WsClientManagerConfig> getConfig({required LogsHelper logsHelper}) async {
    final config = await super.getConfig(logsHelper: logsHelper);

    return config.copyWith(msgParsers: [MyEventParser(parentLogger: logsHelper)]);
  }
}
```

### Give the configuration without a configuration manager

An application which learns the address of the server from somewhere else than its configuration
files, such as another manager, derives from `AbsWebsocketClientManager`. Only the address is
required. By default, the manager connects when it is initialized, with no parser and no protocol,
and the other values are the defaults listed in [Configuration](#configuration).

```dart
class MyWsBuilder extends AbsWebsocketClientBuilder<MyWsManager> {
  const MyWsBuilder() : super(MyWsManager.new);

  @override
  Iterable<Type> dependsOn() => [...super.dependsOn(), MyServerManager];
}

class MyWsManager extends AbsWebsocketClientManager {
  @override
  Future<WsClientManagerConfig> getConfig({required LogsHelper logsHelper}) async =>
      WsClientManagerConfig(
        uri: globalGetIt().get<MyServerManager>().webSocketUri,
        msgParsers: [MyEventParser(parentLogger: logsHelper)],
      );
}
```

The builder depends on every manager `getConfig` reads, so they are initialized first.

### Authenticate the connection

Add `MixinTokenWsClientManager` to the manager. When the users sign in with
[act_shared_auth](../act_shared_auth/README.md), add `MixinAuthServiceWsClientManager` after it: it
gives the access token of the signed in user.

```dart
class MyWsBuilder extends AbsWebsocketClientBuilder<MyWsManager> {
  const MyWsBuilder() : super(MyWsManager.new);

  @override
  Iterable<Type> dependsOn() => [...super.dependsOn(), AppConfigManager, AppAuthManager];
}

class MyWsManager extends WebsocketClientManager
    with MixinTokenWsClientManager, MixinAuthServiceWsClientManager {
  MyWsManager() : super(configGetter: globalGetIt().get<AppConfigManager>);

  @override
  AbsAuthManager Function() get authGetter => globalGetIt().get<AppAuthManager>;
}
```

When the token comes from somewhere else, `MixinTokenWsClientManager` is enough: give it the token,
or an error when there is none.

```dart
class MyWsManager extends WebsocketClientManager with MixinTokenWsClientManager {
  MyWsManager() : super(configGetter: globalGetIt().get<AppConfigManager>);

  @override
  Future<ResultWithRequiredValue<MixinResultStatus, String>> getToken() async {
    final token = await globalGetIt().get<MyTokenManager>().readToken();

    return BoolResultWithRequiredValue.fromValue(value: token);
  }
}
```

### Connect to a server which expects something else

The manager of the application overrides the first of these methods which is enough:

- `getTokenHeaders` writes the token in the headers the way the server reads it. It is only called
  where the headers can be sent.
- `getTokenProtocols` writes the token in the sub protocols the way the server reads it. It is only
  called in a browser. The server has to answer with one of the sub protocols it is asked for,
  otherwise the browser closes the connection.
- `getHeaders` gives headers which aren't about the token. A browser can't send them: the attempt
  fails, and the logs name the headers.
- `createChannel` creates the channel itself, for instance to add a parameter to the address.

```dart
class ThirdPartyWsManager extends WebsocketClientManager
    with MixinTokenWsClientManager, MixinAuthServiceWsClientManager {
  ...

  @override
  Future<Map<String, String>> getTokenHeaders({required String token}) async => {
    "X-Api-Key": token,
  };

  @override
  Future<List<String>> getTokenProtocols({required String token}) async => ["bearer", token];
}
```

Some servers only read the token in the address. The token is then in the logs of the server and of
the proxies on the way, so keep this for a server which leaves no choice:

```dart
class AddressTokenWsManager extends WebsocketClientManager
    with MixinTokenWsClientManager, MixinAuthServiceWsClientManager {
  ...

  @override
  Future<Map<String, String>> getTokenHeaders({required String token}) async => {};

  @override
  Future<List<String>> getTokenProtocols({required String token}) async => [];

  @override
  Future<ResultWithRequiredValue<MixinResultStatus, WebSocketChannel>> createChannel({
    required Uri uri,
    required Map<String, String> headers,
    Iterable<String>? protocols,
  }) async {
    final tokenResult = await getToken();
    if (tokenResult.isError) {
      return ResultWithRequiredValue(status: tokenResult.status, extraInfo: tokenResult.extraInfo);
    }

    return super.createChannel(
      uri: uri.replace(queryParameters: {...uri.queryParameters, "token": tokenResult.value}),
      headers: headers,
      protocols: protocols,
    );
  }
}
```

`getToken`, `getHeaders` and `createChannel` return a result. `BoolResultWithRequiredValue` is
enough for most overrides, and an application which has its own errors gives them as the status. On
an error, the manager logs the status and the extra info, the attempt fails, and the automatic
reconnection goes on.

```dart
enum MyWsError with MixinResultStatus {
  ok(isSuccess: true, canBeRetried: false),
  noDevice(isSuccess: false, canBeRetried: true);
  ...
}

class DeviceWsManager extends WebsocketClientManager {
  ...

  @override
  Future<ResultWithRequiredValue<MyWsError, Map<String, String>>> getHeaders() async {
    final deviceId = await globalGetIt().get<MyDeviceManager>().readId();
    if (deviceId == null) {
      return const ResultWithRequiredValue(status: MyWsError.noDevice);
    }

    return ResultWithRequiredValue(status: MyWsError.ok, value: {"X-Device": deviceId});
  }
}
```

### Read the events of the server

```dart
enum ServerEvents with MixinStringValueType {
  itemAdded,
  itemRemoved;

  @override
  String? get stringValueOverride => null;
}

class MyEventParser extends AbsWsEventMsgParser<ServerEvents> {
  MyEventParser({super.parentLogger})
    : super(eventsList: ServerEvents.values, logsCategory: "items") {
    registerEventCallback(ServerEvents.itemAdded, _onItemAdded);
  }

  Future<void> _onItemAdded(dynamic data) async {
    ...
  }
}
```

## Configuration

These keys are read by a manager which has `MixinFromConfigWsClientManager`, such as
`WebsocketClientManager`:

- `webSocket.client.url` (string): the server the application talks to. It has no default, and an
  application which names none does not start.
- `webSocket.client.logReceivedMsg` (bool, `false`): writes every message received.
- `webSocket.client.connectTimeout` (int, `10000`): the time an attempt to connect has to succeed,
  in milliseconds.
- `webSocket.client.autoReconnect.enable` (bool, `true`): connects again after a drop.
- `webSocket.client.autoReconnect.initDuration` (int, `500`): the first wait, in milliseconds.
- `webSocket.client.autoReconnect.maxDuration` (int, `3000`): the longest wait, in milliseconds.

## Testing

The tests run a real WebSocket server on the loopback, on a port the machine chooses, and drive
the manager against it: the connection it opens at the start or on request, the messages which go
each way, the socket the server closes under it, the connection it opens again by itself and the
one it does not when the application said not to, and the manager which stops answering once it is
closed.

They wait for what the manager says on its stream rather than for a delay, and the reconnection of
a manager under test waits milliseconds where a real one waits seconds.

The configuration is read both ways: given by the application, and from its configuration manager.

The server keeps the `Authorization` header it receives, which is how the tests cover the token of
each mixin, the one which is renewed before a reconnection and the one which is missing. It can also
hold its answers back: the tests then cover the attempt which takes too long, and the socket which
opens too late and is closed.

What only happens in a browser is not covered: the tests run on the Dart VM.

The parser of events is driven without a socket, on the messages it is handed, including the ones
it drops.

```console
> dart test
```
