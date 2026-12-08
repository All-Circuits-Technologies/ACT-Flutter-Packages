<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>

SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1
-->

# ACT-Flutter-Packages - Agent Guidelines

> This is the entry point for AI coding agents working in this repository, following the
> [agents.md](https://agents.md/) convention. It links to the documentation instead of repeating
> it.

This repository is a mono repository of Dart and Flutter packages. They are not published on
pub.dev: applications use them through `path` dependencies.

## Repository layout

- `dart/` holds the pure Dart packages: they do not depend on Flutter, and run on the Dart VM (a
  script, a server, tests) as well as in a Flutter application.
- `flutter/` holds the packages which depend on Flutter.
- A Flutter application uses the packages of both folders: look for the code a Flutter change needs
  in `dart/` too.
- A new package which does not depend on Flutter goes in `dart/`; the other ones go in `flutter/`.
- `libs/ACT-Contributing` is a git submodule holding the coding standards the code follows.

## Coding standards

The code follows the coding standards at the version the `libs/ACT-Contributing` submodule points
at. Before writing code, fetch it with `git submodule update --init libs/ACT-Contributing`, read
[`coding-standards.md`](libs/ACT-Contributing/software/coding-standards.md), then the standards it
lists for the files the change touches: the global standards, then the Flutter or shell standards.

Part of the existing code predates these standards: do not take it as a model. New code, and the
code a change touches, follow the standards.

## Tests

Write the tests as described in the [Tests](README.md#tests) section of the README: where they
live, how deep they go, how they are written, and which fakes are shared.

## Checks before pushing

- In each package the change touches, run `flutter analyze --fatal-infos .`, then `flutter test`
  when the package has a `test` folder. In a package of `dart/`, run `dart analyze --fatal-infos .`
  and `dart test` instead.
- After a change of a `mono_pkg.yaml` file, run `tool/mono_repo_generate.sh` from the repository
  root and commit the files it generates.
- Change `.github/workflows/dart.yml` and `tool/ci.sh` only through `tool/mono_repo_generate.sh`:
  it generates them.
- After a change of a shell script, run `tool/shellcheck_all.sh` from the repository root: the CI
  runs ShellCheck with the options of [`.shellcheckrc`](.shellcheckrc).
- The CI lints the Markdown files with `markdownlint-cli2` and the configuration of
  [`.markdownlint.yaml`](.markdownlint.yaml): lines are up to 100 characters long.

## Licensing (REUSE)

The CI runs `reuse lint`:

- Add an SPDX header to each new file, in a comment the format of the file supports. When the
  format has no comment, add a sibling `<file>.license` file carrying the header.
- Reference only a license which has a text file in [`LICENSES/`](LICENSES/).

The full duties are in the
[`CONTRIBUTING.md`](libs/ACT-Contributing/CONTRIBUTING.md) of ACT-Contributing.

## Contribution workflow

- Write everything in English: code, documentation, commit messages, branch names, issues and pull
  requests.
- Start each change from a GitHub issue of this repository.
- Name the branch `<issue number>-<slug>`, with the number of that GitHub issue, never a number
  from another issue tracker.
- Create no branch for a project or an application which uses the packages: a change made for one
  of them goes through its own issue, branch and pull request, like any other change.
- Open the pull request against `master`. It is merged after review.

## Public content

This repository is public. The code, the documentation, the issues, the pull requests and the
commit messages name no application or client which uses the packages, and link to no private
resource.
