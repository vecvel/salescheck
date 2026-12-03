# Security

## Supported versions

Only the latest release in the stores (currently 1.5.x) gets security fixes.

## Reporting a vulnerability

Please don't open a public issue. Report it privately through
[GitHub's private vulnerability reporting](https://github.com/vecvel/salescheck/security/advisories/new)
or by email to support@vecvel.com, with the steps to reproduce and the app
version and platform.

You'll get a reply within a few days. Once a fix is out in the stores, the
report can be made public, with credit if you want it.

## How data is handled

- Shop data stays on the device. Backups go to the user's own Google Drive or
  to a file they choose.
- AI chat sends messages straight from the device to the AI provider the user
  set up. API keys are kept in secure storage (the Keychain on Apple devices,
  Keystore-backed storage on Android) and never go into backups.
- Salescheck runs no server of its own. Subscriptions are handled by the App
  Store and Google Play through RevenueCat.
