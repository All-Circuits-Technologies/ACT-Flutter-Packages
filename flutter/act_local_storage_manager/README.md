<!--
SPDX-FileCopyrightText: 2020 - 2023 Sami Kouatli <sami.kouatli@allcircuits.com>

SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1
-->

# ACT local storage manager <!-- omit from toc -->

## Table of contents

- [Table of contents](#table-of-contents)
- [Presentation](#presentation)
- [Architecture](#architecture)
  - [The two storages](#the-two-storages)
  - [The items](#the-items)
  - [The managers](#the-managers)
- [How to use](#how-to-use)
  - [Installation](#installation)
  - [Declare the values of an application](#declare-the-values-of-an-application)
  - [Register the managers](#register-the-managers)
  - [Read and write a value](#read-and-write-a-value)
  - [Handle an unreachable secure storage](#handle-an-unreachable-secure-storage)
- [Configuration](#configuration)
- [Testing](#testing)

## Presentation

This package keeps the values an application has to remember between two runs. It offers two
storages, and the choice between them is the one which matters: the properties are written in clear
text, the secrets are written where the platform keeps its secrets.

It decides nothing about what an application stores: which values exist, under which keys and of
which type is declared by the application, one member per value.

The storages themselves are the ones of
[shared_preferences](https://pub.dev/packages/shared_preferences) and of
[flutter_secure_storage](https://pub.dev/packages/flutter_secure_storage).

## Architecture

### The two storages

| Storage    | Written where                | Types                                    |
| ---------- | ---------------------------- | ---------------------------------------- |
| Properties | A clear text file of the app | `bool`, `int`, `double`, `String`, lists |
| Secrets    | The keychain or the keystore | `bool`, `int`, `double`, `String`        |

Neither survives the application being uninstalled, nor its data being cleared by the user. A
property is readable by an advanced user or by any application on a rooted device, which is what
makes the difference between the two.

The secrets are written as strings, which is why they support fewer types than the properties: a
value is cast to a string on the way in and parsed on the way out.

The secrets may be unreachable:

- on iOS, between a restart of the device and the first time it is unlocked,
- on Linux, when no keyring (a Secret Service, such as `gnome-keyring`) is running, as in a minimal
  desktop, a WSL distribution or a container, or when it stays locked.

The application still starts, and [each access tells that it
failed](#handle-an-unreachable-secure-storage).

### The items

An item is one value: a key, a type, and the two methods to read and write it. The kind of item
says which storage the value goes to, and whether the application parses it itself:

```mermaid
flowchart TD
    item["AbsStorageItem"]
    item --> prefs["SharedPreferencesItem"]
    item --> secret["SecretItem"]
    prefs --> prefsParser["SharedPrefsItemWithParser"]
    secret --> secretParser["SecretItemWithParser"]
```

The two items with a parser are for the values which are not of a type the storage knows: the
application gives the two functions which turn its value into a stored one and back. Storing a null
value deletes the key, in every kind of item.

The storages are reached through two singletons rather than through the managers, because an item
is declared as a member of a manager which is abstract: it could not find its own manager back.
Those singletons are internal to the package. An item reads and writes through the singleton it
names with `storage`, which is all a kind of item has to tell.

Each singleton emits every write made to it on its `eventStream`: a value stored or deleted under a
key, or the whole storage cleared. The `updateStream` of an item pushes those of its key, as `load`
would read them back, so a part of an application can follow a value it does not own:

- the value of each write, even when it does not change: a listener which wants the changes only
  uses `distinct()`,
- `null` once the key is deleted or the storage cleared,
- `null` for a value which cannot be read as the type of the item: written by an item of another
  type, or refused by its parser.

Every item of a key sees what any of them writes. Only the writes made through the singletons, in
the running process, are seen.

### The managers

`AbstractPropertiesManager` and `AbstractSecretsManager` are what an application derives, one
member per value. Beyond holding those members, each does one thing when it is initialized:

- the properties manager reads whether the application has already been started, and remembers that
  it now has. `isFirstStart` stays true for the whole run which discovered it. It is false when the
  properties cannot be read, and the next start reads them again,
- the secrets manager reads that answer and, on a first start, clears the secrets. This is needed
  on iOS, where the keychain outlives the application: without it, an application which is
  reinstalled would find the secrets of its previous install. If the secrets cannot be cleared, the
  next starts try again until they are.

The secrets manager therefore depends on the properties manager and on the configuration of the
application, which is what the `dependsOn` of its builder declares.

## How to use

### Installation

Add the package to the `dependencies` of your package:

```yaml
dependencies:
  act_local_storage_manager:
    path: ../act_local_storage_manager
```

### Declare the values of an application

```dart
class AppPropertiesManager extends AbstractPropertiesManager {
  final lastOpenedPage = const SharedPreferencesItem<String>("lastOpenedPage");

  final theme = SharedPrefsItemWithParser<AppTheme, String>(
    "theme",
    parser: AppTheme.parse,
    castTo: (theme) => theme.name,
  );
}

class AppSecretsManager extends AbstractSecretsManager {
  const AppSecretsManager({required super.propertiesGetter, required super.confGetter});

  final refreshToken = const SecretItem<String>("refreshToken", doNotMigrate: true);
}
```

`doNotMigrate` keeps a secret on the device it was written on, which only means something on iOS.

The configuration manager of the application has to carry the variable this package reads:

```dart
class AppConfigManager extends AbstractConfigManager with MixinStoresConf {
  AppConfigManager({required super.logger});
}
```

### Register the managers

Register the managers in `registerManagers` of the [global manager of the application](../act_global_manager/README.md#write-the-global-manager-of-the-application):

```dart
class AppPropertiesBuilder extends AbstractPropertiesBuilder<AppPropertiesManager> {
  const AppPropertiesBuilder(super.factory);
}

class AppSecretsBuilder
    extends AbstractSecretsBuilder<AppPropertiesManager, AppConfigManager, AppSecretsManager> {
  const AppSecretsBuilder(super.factory);
}

registerManagerAsync(AppPropertiesBuilder(AppPropertiesManager.new));
registerManagerAsync(
  AppSecretsBuilder(
    () => AppSecretsManager(
      propertiesGetter: globalGetIt().get<AppPropertiesManager>,
      confGetter: globalGetIt().get<AppConfigManager>,
    ),
  ),
);
```

### Read and write a value

```dart
final properties = globalGetIt().get<AppPropertiesManager>();

await properties.lastOpenedPage.store("home");
final pageResult = await properties.lastOpenedPage.load();
if (pageResult.isSuccess) {
  // The value is null when nothing is stored under the key
  final page = pageResult.value;
}

// Forget the value, false if it could not be removed
final isDeleted = await properties.lastOpenedPage.delete();
```

`load` returns a `ResultWithBoolStatus` (package `act_dart_result`): a success whose value is null
tells that the key is absent, and an error that the read failed, or that the value stored cannot be
read as the type of the item. The failures of the storages are logged.

A value which is written elsewhere in the application can be followed:

```dart
properties.theme.updateStream.listen(_onThemeChanged);
```

### Handle an unreachable secure storage

When the secure storage cannot be reached, `load` returns an error, `store` and `delete` return
false, and the failure is logged. Load the secret a feature needs to know whether the feature can be
offered:

```dart
final secrets = globalGetIt().get<AppSecretsManager>();

final tokenResult = await secrets.refreshToken.load();
if (tokenResult.isError) {
  // The secret cannot be read: tell the user that the feature is unavailable
} else if (tokenResult.value == null) {
  // The storage answers, and no secret is stored yet
}
```

If the secrets of a previous install cannot be cleared on the first start, each next start tries
again until it succeeds. The secrets stored in the meantime are cleared too, so the user may have to
sign in again once.

## Configuration

| Key                                 | Default | What it does                                    |
| ----------------------------------- | ------- | ----------------------------------------------- |
| `stores.secrets.cleanWhenReInstall` | `true`  | Clears the secrets on the first start of an app |

Set it to false for an application which is expected to find its secrets again after being
reinstalled.

## Testing

The tests write and read through the real items, over the in memory storages the two plugins offer
to a test. They cover every type each storage accepts, the value which is replaced, the one which
is forgotten because it was deleted or stored as null, and the types which are refused because
neither storage knows how to keep them.

The items with a parser are covered on the value they parse back, on the value which cannot be
parsed and comes back as null, and on the cast which refuses a value. The streams are covered
on what the singletons emit for a value stored, a key deleted and a storage cleared, and on what an
item pushes of them: its own type, the value parsed, the writes of another item of the same key,
and the value its type or its parser cannot read.

The managers are driven through their initialization: the first start which is announced once and
not the next time, the secrets which are cleared on that first start, and the ones which are kept
because the application has already been started or because the configuration says so. A first start
is also driven with a secure storage which cannot be reached, and the next ones with a cleanup to try
again.

```console
> flutter test
```
