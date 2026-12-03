#!/usr/bin/env bash
# Writes placeholder Firebase config files where the real ones are missing,
# so the app builds and runs without access to the Firebase project. Google
# sign-in (Drive backup) only works with the real files from
# `flutterfire configure`. Existing files are never overwritten.
set -euo pipefail
cd "$(dirname "$0")/../.."

write() {
  local path="$1"
  if [ -e "$path" ]; then
    echo "keep  $path"
  else
    cat > "$path"
    echo "wrote $path (placeholder)"
  fi
}

write lib/firebase_options.dart <<'EOF'
// Placeholder written by scripts/firebase/placeholder_config.sh.
// Run `flutterfire configure` for the real file.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return _options('web');
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => _options('android'),
      TargetPlatform.iOS || TargetPlatform.macOS => _options('ios'),
      _ => _options('web'),
    };
  }

  static FirebaseOptions _options(String platform) => FirebaseOptions(
        apiKey: 'placeholder',
        appId: '1:000000000000:$platform:0000000000000000000000',
        messagingSenderId: '000000000000',
        projectId: 'salescheck-placeholder',
      );
}
EOF

write android/app/google-services.json <<'EOF'
{
  "project_info": {
    "project_number": "000000000000",
    "project_id": "salescheck-placeholder",
    "storage_bucket": "salescheck-placeholder.appspot.com"
  },
  "client": [
    {
      "client_info": {
        "mobilesdk_app_id": "1:000000000000:android:0000000000000000000000",
        "android_client_info": { "package_name": "com.vecvel.salescheck" }
      },
      "oauth_client": [],
      "api_key": [{ "current_key": "placeholder" }],
      "services": { "appinvite_service": { "other_platform_oauth_client": [] } }
    }
  ],
  "configuration_version": "1"
}
EOF

for platform in ios macos; do
  write "$platform/Runner/GoogleService-Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>API_KEY</key><string>placeholder</string>
  <key>GCM_SENDER_ID</key><string>000000000000</string>
  <key>PLIST_VERSION</key><string>1</string>
  <key>BUNDLE_ID</key><string>com.vecvel.salescheck</string>
  <key>PROJECT_ID</key><string>salescheck-placeholder</string>
  <key>STORAGE_BUCKET</key><string>salescheck-placeholder.appspot.com</string>
  <key>GOOGLE_APP_ID</key><string>1:000000000000:ios:0000000000000000000000</string>
</dict>
</plist>
EOF
done
