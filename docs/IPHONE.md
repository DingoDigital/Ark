# iPhone and iPad

The same app. What's its own: `tool/AppDelegate.swift` (what `MainActivity.kt` is for Android), the `ios` part of
`tool/native.mjs`, and the `ios` job in `build.yml`. On `main` it runs with `[ios]` in the commit message, on a branch by hand (`-F ios=true`); only `main`
sends to TestFlight.

## How it's checked
- `integration_test/device_test.dart` runs in a simulator: the start, the key, SQLite, PDFium, each word of the line to Swift.
- Then Ark is started on an iPhone and an iPad; the build's `ios-launch` file has a picture and the log of both. Look at them:
  the iPhone shows Home, since the key of the test before is still there after the app was deleted (as on a real one); the iPad shows
  the first start. An error there also draws a first frame, so the build doesn't notice it by itself.
- Not possible there: the camera, a file from JW Library, how smooth it is, a reminder that really comes. Those are for the real thing.

## How it behaves
- Files come in as a copy in Ark's Inbox or its temporary folder. That copy is deleted once it's read.
- Ark offers itself for every kind of file (`public.data`): JW Library may have its own name for `.jwlibrary`, which ours
  wouldn't match. Too often in the list? Find that name on a real iPhone, then narrow it.
- The vault is left out of iCloud's and a computer's backup, as on Android, and its key stays on the device.
- The key outlives the app when it's deleted. Without its file, `Ark.start` begins anew with that key and a new device name.
- Reminders: at most 60 are set ahead, by the clock on the wall.
- A locked Ark is covered in the app switcher. Screenshots can't be stopped there.
- Updates come through TestFlight; Ark doesn't look for them itself.
- Photos arrive as JPEG (HEIC can't be shown everywhere); PNG and GIF as they are.

## TestFlight
Needs four secrets in GitHub: `APPSTORE_KEY` (the whole text of the .p8 file, role Admin), `APPSTORE_KEY_ID`,
`APPSTORE_ISSUER_ID`, `APPLE_TEAM_ID`. All four are in and work (2027-01-02); ask again without sending anything: run Build
by hand with "keys" ticked. Then a person makes the app in App Store Connect (the build says how), and adds the tester.

**Encryption.** Ark encrypts what it keeps with well-known methods that it brings along itself, not Apple's. Apple's help says of
that kind: the French form is needed if the app is offered in the App Store in France, and names no other paper. So the build no
longer says "uses none": App Store Connect asks at each build until Luca has answered, and the answer can then go in `Info.plist`.
**France is left out** (Luca, 2027-01-02): untick it under Availability when the app is made.
