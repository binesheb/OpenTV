"""Configure persistent release signing from the environment; never commit credentials."""
import os
from pathlib import Path

keys = ("OPENTV_KEYSTORE_PATH", "OPENTV_KEYSTORE_PASSWORD", "OPENTV_KEY_ALIAS", "OPENTV_KEY_PASSWORD")
values = [os.environ.get(k) for k in keys]
if not any(values):
    print("No persistent signing key configured; debug-signed test artifact only.")
    raise SystemExit(0)
if not all(values) or not Path(values[0]).is_file():
    raise SystemExit("Incomplete OpenTV signing configuration")
path = Path("android/app/build.gradle.kts")
source = path.read_text()
marker = "signingConfig = signingConfigs.getByName(\"debug\")"
if source.count(marker) != 1 or source.count("    buildTypes {") != 1:
    raise SystemExit("Unexpected Flutter Gradle template; review signing configuration")
source = source.replace("    buildTypes {", """    signingConfigs {
        create("opentvRelease") {
            storeFile = file(System.getenv("OPENTV_KEYSTORE_PATH"))
            storePassword = System.getenv("OPENTV_KEYSTORE_PASSWORD")
            keyAlias = System.getenv("OPENTV_KEY_ALIAS")
            keyPassword = System.getenv("OPENTV_KEY_PASSWORD")
        }
    }
    buildTypes {""").replace(marker, 'signingConfig = signingConfigs.getByName("opentvRelease")')
path.write_text(source)
