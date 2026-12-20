#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
flutter create --platforms=android,ios --org tech.bnsh --project-name bnsh_tv .
python3 - <<'PY'
from pathlib import Path
p=Path('android/app/src/main/AndroidManifest.xml')
s=p.read_text()
if 'android.permission.INTERNET' not in s:
    s=s.replace('<application','<uses-permission android:name="android.permission.INTERNET" />\n    <application',1)
p.write_text(s)
PY
rm -f test/widget_test.dart
flutter pub get
flutter test
flutter build apk --release
