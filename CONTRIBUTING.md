# Contributing

Thanks for helping with Salescheck. Bug reports, fixes and translations are all welcome.

## Setup

You need Flutter 3.50 (stable) and, for Android builds, Java 25.

```bash
git clone https://github.com/vecvel/salescheck.git
cd salescheck
scripts/firebase/placeholder_config.sh
flutter pub get
(cd packages/salescheck_ai && dart pub get)
```

The Firebase config files are not in the repo. `placeholder_config.sh` writes
stand-ins so the app builds and runs; only Google sign-in (Drive backup) needs
the real files, which maintainers create with `flutterfire configure`.

## Run and test

```bash
flutter run
flutter analyze
flutter test
(cd packages/salescheck_ai && dart test)
```

Every pull request runs the same checks plus Android, iOS and macOS builds
(see `.github/workflows/build.yml`).

## Code

- `lib/` is the app, `packages/salescheck_ai/` the chat engine and provider
  adapters, `test/` the tests.
- Add or update tests for behaviour you change.
- User-facing text goes in `lib/l10n/app_en.arb` (and the `hi`, `bn`, `as`
  files when you can), then `flutter gen-l10n`.
- Keep comments for the why, not the what.

## Pull requests

1. Fork and branch from `main` (`fix/backup-restore`, `feature/csv-dates`).
2. Keep each pull request to one change, with a short description of what
   and why.
3. Commit messages are short and in the imperative: `Fix due total after
   part payment`.

## Bugs and ideas

Open an issue with the app version, device and steps to reproduce. For
security problems, follow [SECURITY.md](SECURITY.md) instead.

By contributing you agree that your work is licensed under the
[GPL-3.0](LICENSE) and that you follow the [Code of Conduct](CODE_OF_CONDUCT.md).
