# Android release builds for Google Play

Play needs an app bundle (`.aab`) signed with your **upload key**. Play App Signing then signs the
app that reaches phones with Google's app signing key. The upload key and its passwords stay on your
computer only. They are never committed, and you never paste them in a chat.

## 1. Make the upload key (once)

Run this in PowerShell. Keep the key outside the repository, for example in your user folder:

```powershell
keytool -genkeypair -v -keystore "$HOME\askyaway-upload.jks" -alias upload -keyalg RSA -keysize 4096 -validity 10000
```

`keytool` asks for a password and a name. The name is not shown to users.

Back up the `.jks` file and its password somewhere safe, such as your password manager. If you lose
them, Play support can reset the upload key, but that takes a few days.

## 2. Tell Gradle where the key is

Create `android/keystore.properties`. Git ignores this file. Put in:

```properties
storeFile=C:/Users/<you>/askyaway-upload.jks
storePassword=<the keystore password>
keyAlias=upload
keyPassword=<the key password>
```

Use forward slashes in the path. Without this file, release builds are made unsigned.

## 3. Build the bundle

Every upload needs a higher version code than the last one. Pass it on the command line:

```powershell
cd android
.\gradlew.bat :app:bundleRelease -PversionCode=2
```

Run it from the repository folder: `gradlew.bat` is in `android/`. The bundle is written to `android/app/build/outputs/bundle/release/app-release.aab`.

## 4. Upload

In Play Console:

1. Go to Testing, then Internal testing, then Create new release.
2. Upload `app-release.aab`.
3. On the first upload, Play offers Play App Signing. Accept it, and Play registers this key as
   your upload key.

Then do the following:

- Add your testers' accounts.
- Open the testing link from that page with the tester account and accept the invite.
- After you've accepted, install the app from Play.
- To test purchases on the emulator, sign in to the Play Store there with the tester account. Your
  in-app products then load in the paywall. License testers pay nothing.

## After the first upload

- Under Setup, App signing, Play shows the SHA-1 of the app signing key and of the upload key.
- Use those SHA-1s to limit the Firebase API key in Google Cloud Console (APIs & Services,
  Credentials) to Android apps with package `app.askyaway.android`.
