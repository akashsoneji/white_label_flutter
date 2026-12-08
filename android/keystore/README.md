# Android Release Signing — Keystore Reference

> **This file is safe to commit. It contains NO passwords.**
> Keystores live in the repo-root `keystores/<flavor>/` folder. Passwords are only in
> each flavor's gitignored `<flavor>.properties` and `<flavor>_keystore_info.txt`
> (also backed up in `~/keystore-backups/whitelabel/`).

## How per-flavor signing works
Each brand flavor is signed with its OWN keystore. `android/app/build.gradle.kts`
loops the brand flavors and, for any flavor that has a
`keystores/<flavor>/<flavor>.properties` file, creates a matching
`signingConfig` and assigns it in `productFlavors`. Flavors WITHOUT their own
properties file fall back to the global `release` key (if `android/keystore.properties`
exists) or the `debug` key.

- Selection is automatic by **flavor name** — `--flavor proactive` uses
  `keystores/proactive/proactive.properties` → its `storeFile` (`pippro.jks`,
  relative to that folder).
- Adding a new flavor needs ONLY a new `keystores/<flavor>/` folder + files —
  NO `build.gradle.kts` change.

## Folder layout
```
keystores/
└── <flavor>/
    ├── <flavor>.jks                  (committed — the signing key)
    ├── <flavor>.properties           (gitignored — storeFile/passwords/alias)
    └── <flavor>_keystore_info.txt    (gitignored — every keytool question + answer,
                                       fingerprints, how to move to a new machine)
```

## Flavors with their own keystore
| Flavor | Keystore path | Alias | Password convention |
|--------|---------------|-------|---------------------|
| pipze     | `keystores/pipze/pipze.jks`       | `pipze`  | `<alias>@123` |
| baazex    | `keystores/baazex/baazex.jks`     | `baazex` | `<alias>@123` |
| proactive | `keystores/proactive/pippro.jks`  | `pippro` | `<alias>@123` |
| giivaa    | `keystores/giivaa/giivaa.jks`     | `giivaa` | `<alias>@123` |

## Generate a keystore (new flavor)
```
keytool -genkeypair -v -keystore keystores/<flavor>/<flavor>.jks -storetype PKCS12 \
  -keyalg RSA -keysize 2048 -validity 10000 -alias <flavor> \
  -storepass <flavor>@123 -keypass <flavor>@123 \
  -dname "CN=<Brand Name>, OU=<flavor>, O=<Brand Name>, L=NA, ST=NA, C=NA"
```
Then create `keystores/<flavor>/<flavor>.properties`:
```
storeFile=<flavor>.jks
storePassword=<flavor>@123
keyAlias=<flavor>
keyPassword=<flavor>@123
```
and `keystores/<flavor>/<flavor>_keystore_info.txt` (copy an existing one), then
back the folder up to `~/keystore-backups/whitelabel/<flavor>/`.

## Build an AAB at 1.0.0
```
flutter build appbundle --flavor <flavor> --build-name=1.0.0 --build-number=1
```
Output: `build/app/outputs/bundle/<flavor>Release/app-<flavor>-release.aab`

## Verify the signing key
```
unzip -l build/app/outputs/bundle/<flavor>Release/app-<flavor>-release.aab | grep 'META-INF/.*\.RSA$'
```
The signing block should be `META-INF/<FLAVOR>.RSA` (flavor name), NOT `META-INF/ANDROIDD.RSA`
(which would mean the debug key was used).

## Backup (IMPORTANT — do NOT put keystores in assets/)
`assets/` ships inside the APK/AAB and is committed to git, so keystores/passwords
there would become PUBLIC. Back up OUTSIDE the repo instead:
```
mkdir -p ~/keystore-backups/whitelabel
cp -R android/keystore/pipze android/keystore/baazex android/keystore/pippro ~/keystore-backups/whitelabel/
```
Or an encrypted zip for cloud/USB:
```
zip -er ~/keystore-backups-whitelabel.zip android/keystore/pipze android/keystore/baazex android/keystore/pippro
```
Also enable **Play App Signing** per app so Google can reset the upload key if a `.jks` is ever lost.

## Build environment note
Gradle requires **JDK 17** (set via `android/gradle.properties` → `org.gradle.java.home`).
JDK 25 fails with `java.lang.IllegalArgumentException: 25.0.2` before the script even evaluates.
