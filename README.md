<p align="center">
  <img src="assets/images/logo-rounded.png" alt="Salescheck logo" width="96" height="96">
</p>

<h1 align="center">Salescheck</h1>

<p align="center">Sales, dues and stock tracker for small shops.</p>

<p align="center">
  <a href="https://github.com/vecvel/salescheck/actions/workflows/build.yml"><img src="https://github.com/vecvel/salescheck/actions/workflows/build.yml/badge.svg" alt="Build"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-blue" alt="License: GPL-3.0"></a>
  <img src="https://img.shields.io/badge/platforms-Android%20%7C%20iOS%20%7C%20iPadOS%20%7C%20macOS-lightgrey" alt="Platforms: Android, iOS, iPadOS, macOS">
</p>

Salescheck replaces the paper notebook at a shop counter. Record a sale in a
few taps, see the day's revenue and profit, keep track of who owes what, and
manage stock, purchases and expenses. It's built with Flutter for Android,
iPhone, iPad and Mac, in English, Hindi, Bengali and Assamese, and everything
stays on the device.

## Contents

- [Screenshots](#screenshots)
- [Features](#features)
- [Download](#download)
- [Getting started](#getting-started)
- [Project structure](#project-structure)
- [Contributing](#contributing)
- [License](#license)
- [Contact](#contact)

## Screenshots

<p align="center">
  <img src="ios/fastlane/screenshots/en-US/01_iPhone_6.7_01.png" alt="Home with today's sales" width="200">
  <img src="ios/fastlane/screenshots/en-US/02_iPhone_6.7_02.png" alt="AI chat answering in Hindi" width="200">
  <img src="ios/fastlane/screenshots/en-US/05_iPhone_6.7_05.png" alt="Customers and dues" width="200">
  <img src="ios/fastlane/screenshots/en-US/07_iPhone_6.7_07.png" alt="Analytics" width="200">
</p>

## Features

- **Sales**: one product or a basket of items, discounts, GST, cash or online
  payment, and receipt photos.
- **Pay later and dues**: customer ledgers, part payments, credit and payment
  reminders.
- **Products and stock**: stock levels, low-stock alerts, barcode scanning,
  purchases and expenses.
- **Analytics**: profit trends, payment methods and top products.
- **Documents**: PDF invoices and customer statements, and CSV import and
  export for products, customers and sales.
- **Backup**: to your own Google Drive, or to a backup file you can restore on
  any device.
- **AI chat** (Premium): ask about sales, dues and stock by typing or speaking,
  and add sales, customers or payments after you confirm. It uses your own AI
  provider and key (Gemini, ChatGPT, Claude, Grok, OpenRouter or any
  OpenAI-compatible endpoint); chats go straight from the device to that
  provider.
- **Layouts** for phones, tablets (list and detail side by side) and the Mac.

## Download

| Platform | Get it | Requires |
| --- | --- | --- |
| Android | [Google Play](https://play.google.com/store/apps/details?id=com.vecvel.salescheck) | Android phone or tablet |
| iPhone and iPad | [App Store](https://apps.apple.com/app/id6795532886) | iOS 15 or later |
| Mac | [Mac App Store](https://apps.apple.com/app/id6795532886?platform=mac) | macOS 12 or later |

Salescheck is free. Salescheck Premium, a monthly or yearly subscription in the
app, unlocks AI chat.

## Getting started

Requirements: Flutter 3.50 (stable), Xcode for iOS and macOS, Android Studio or
the Android SDK with Java 25 for Android.

```bash
scripts/firebase/placeholder_config.sh
flutter pub get
flutter run
```

The Firebase config files are not in the repo; the script writes stand-ins so
the app builds. Google sign-in (Drive backup) needs the real files from
`flutterfire configure`.

Test:

```bash
flutter analyze
flutter test
(cd packages/salescheck_ai && dart pub get && dart test)
```

Release builds read the RevenueCat public SDK keys from `revenuecat.json`
(copy `revenuecat.example.json`); without it Premium shows as unavailable.

```bash
flutter build appbundle --release --dart-define-from-file=revenuecat.json
flutter build ipa --release --dart-define-from-file=revenuecat.json
flutter build macos --release --dart-define-from-file=revenuecat.json
```

Android release signing reads `android/key.properties`; without it release
builds use the debug key. Store uploads go through `android/fastlane` and
`ios/fastlane`.

## Project structure

```
lib/                        app code
packages/salescheck_ai/     chat engine and AI provider adapters
test/                       unit and widget tests
scripts/firebase/           placeholder Firebase config
scripts/logo/               app icon generator
scripts/store_screenshots/  store screenshot and promo image generators
android/ ios/ macos/        platform projects and fastlane setup
```

## Contributing

Issues and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md)
for setup and the pull request flow, the [Code of Conduct](CODE_OF_CONDUCT.md),
and [SECURITY.md](SECURITY.md) for reporting vulnerabilities privately.

## License

Salescheck is licensed under the [GNU General Public License v3.0](LICENSE).

## Contact

Vecvel, support@vecvel.com
