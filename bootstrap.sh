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
import xml.etree.ElementTree as ET
ET.register_namespace('android','http://schemas.android.com/apk/res/android')
ns='{http://schemas.android.com/apk/res/android}'
root=ET.fromstring(s)
for feature in ['android.hardware.touchscreen','android.software.leanback']:
    if not any(e.get(ns+'name')==feature for e in root.findall('uses-feature')):
        ET.SubElement(root,'uses-feature',{ns+'name':feature,ns+'required':'false'})
app=root.find('application')
app.set(ns+'label','BNSH TV')
for activity in app.findall('activity'):
    for intent in activity.findall('intent-filter'):
        if any(e.get(ns+'name')=='android.intent.category.LAUNCHER' for e in intent.findall('category')):
            if not any(e.get(ns+'name')=='android.intent.category.LEANBACK_LAUNCHER' for e in intent.findall('category')):
                ET.SubElement(intent,'category',{ns+'name':'android.intent.category.LEANBACK_LAUNCHER'})
ET.ElementTree(root).write(p,encoding='unicode')
PY
rm -f test/widget_test.dart
flutter pub get
flutter test
flutter build apk --release
