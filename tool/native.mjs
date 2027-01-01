// Makes the generated Android / iOS project ours: icon, version, signing. The native folders are made fresh for every
// build (Capacitor or Flutter) and never committed.   node tool/native.mjs android|ios     BUILD=<number>
import fs from 'node:fs';
import path from 'node:path';
const root = path.join(import.meta.dirname, '..'), at = (...p) => path.join(root, ...p), read = f => fs.readFileSync(f, 'utf8');
const project = JSON.parse(read(at('project.json'))), what = process.argv[2], flutter = fs.existsSync(at('pubspec.yaml'));
const version = flutter ? read(at('pubspec.yaml')).match(/^version: *([\d.]+)/m)[1] : JSON.parse(read(at('package.json'))).version, build = process.env.BUILD ?? '1';
const change = (file, from, to) => { const s = read(file); if (typeof from === 'string' ? !s.includes(from) : s.search(from) < 0) throw Error(`${path.relative(root, file)}: nothing matched ${from}. The generator changed; update tool/native.mjs.`); fs.writeFileSync(file, s.replace(from, to)); };

if (what === 'android') {
  const res = at('android/app/src/main/res');
  for (const d of fs.readdirSync(res)) if (/^mipmap|^drawable-(port|land)/.test(d)) fs.rmSync(path.join(res, d), {recursive: true});
  const put = (d, f, from) => { fs.mkdirSync(path.join(res, d), {recursive: true}); fs.copyFileSync(at(from), path.join(res, d, f)); };
  put('mipmap-xxxhdpi', 'ic_launcher.png', 'icons/app-1024.png'); put('mipmap-xxxhdpi', 'ic_launcher_round.png', 'icons/app-1024.png'); put('mipmap-xxxhdpi', 'ic_launcher_foreground.png', 'icons/foreground-432.png');
  fs.mkdirSync(path.join(res, 'mipmap-anydpi-v26'), {recursive: true});
  for (const n of ['ic_launcher', 'ic_launcher_round']) fs.writeFileSync(path.join(res, 'mipmap-anydpi-v26', n + '.xml'), '<?xml version="1.0" encoding="utf-8"?>\n<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android"><background android:drawable="@color/ground"/><foreground android:drawable="@mipmap/ic_launcher_foreground"/></adaptive-icon>\n');
  fs.rmSync(path.join(res, 'values/ic_launcher_background.xml'), {force: true});
  fs.writeFileSync(path.join(res, 'values/ground.xml'), `<?xml version="1.0" encoding="utf-8"?>\n<resources><color name="ground">${project.colour}</color></resources>\n`);
  // The opening screen: our colour, then the app.
  const splash = ['drawable', 'drawable-v21'].map(d => path.join(res, d)).filter(d => fs.existsSync(d));
  for (const d of splash) { for (const f of ['splash.png', 'launch_background.xml']) fs.rmSync(path.join(d, f), {force: true}); fs.writeFileSync(path.join(d, flutter ? 'launch_background.xml' : 'splash.xml'), '<?xml version="1.0" encoding="utf-8"?>\n<layer-list xmlns:android="http://schemas.android.com/apk/res/android"><item android:drawable="@color/ground"/></layer-list>\n'); }
  change(at('android/app/src/main/AndroidManifest.xml'), /android:label="[^"]*"/, `android:label="${project.name.replace(/&/g, '&amp;').replace(/"/g, '&quot;')}"`);
  // Ark: its own activity, backups and publications shared or opened with it, the internet for sync, and no copy in Google's backup.
  if (flutter) {
    const m = at('android/app/src/main/AndroidManifest.xml');
    fs.copyFileSync(at('tool/MainActivity.kt'), at('android/app/src/main/kotlin/com/dingo/ark/MainActivity.kt'));
    const takes = (action, extra, types) => `<intent-filter><action android:name="android.intent.action.${action}"/><category android:name="android.intent.category.DEFAULT"/>${extra}${types.map(t => `<data android:mimeType="${t}"/>`).join('')}</intent-filter>`;
    change(m, '</activity>', takes('SEND', '', ['application/*', 'text/html', 'text/plain', 'image/*']) + takes('SEND_MULTIPLE', '', ['application/*', 'text/html', 'image/*']) + takes('VIEW', '<data android:scheme="content"/>', ['application/octet-stream', 'application/zip', 'application/pdf', 'application/epub+zip', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document']) + '<meta-data android:name="android.app.shortcuts" android:resource="@xml/shortcuts"/>\n        </activity>');
    // Where the icon is held: a quick note, a study, a recording (lib/catching.dart). Their signs are white on Ark's colour.
    fs.mkdirSync(path.join(res, 'xml'), {recursive: true});
    const quick = [['note', 'Quick note', 'M3,17.25V21h3.75L17.81,9.94l-3.75,-3.75L3,17.25zM20.71,7.04a1,1 0,0 0,0 -1.41l-2.34,-2.34a1,1 0,0 0,-1.41 0l-1.83,1.83 3.75,3.75 1.83,-1.83z'], ['study', 'New study', 'M19,13h-6v6h-2v-6H5v-2h6V5h2v6h6v2z'], ['record', 'Record', 'M12,14a3,3 0,0 0,3 -3V5a3,3 0,0 0,-6 0v6a3,3 0,0 0,3 3zM17,11a5,5 0,0 1,-10 0H5a7,7 0,0 0,6 6.92V21h2v-3.08A7,7 0,0 0,19 11h-2z']];
    fs.writeFileSync(path.join(res, 'values/quick.xml'), `<?xml version="1.0" encoding="utf-8"?>\n<resources>${quick.map(([id, name]) => `<string name="quick_${id}">${name}</string>`).join('')}</resources>\n`);
    fs.writeFileSync(path.join(res, 'xml/shortcuts.xml'), `<?xml version="1.0" encoding="utf-8"?>\n<shortcuts xmlns:android="http://schemas.android.com/apk/res/android">${quick.map(([id]) => `<shortcut android:shortcutId="${id}" android:enabled="true" android:icon="@drawable/quick_${id}" android:shortcutShortLabel="@string/quick_${id}"><intent android:action="com.dingo.ark.DO_${id.toUpperCase()}" android:targetPackage="com.dingo.ark" android:targetClass="com.dingo.ark.MainActivity"/></shortcut>`).join('')}</shortcuts>\n`);
    for (const [id, , d] of quick) fs.writeFileSync(path.join(res, `drawable/quick_${id}.xml`), `<?xml version="1.0" encoding="utf-8"?>\n<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="48dp" android:height="48dp" android:viewportWidth="48" android:viewportHeight="48"><path android:fillColor="#FF7356B4" android:pathData="M24,2a22,22 0,1 0,0 44a22,22 0,1 0,0 -44z"/><group android:translateX="12" android:translateY="12"><path android:fillColor="#FFFFFFFF" android:pathData="${d}"/></group></vector>\n`);
    change(m, '<application', '<uses-permission android:name="android.permission.INTERNET"/>\n    <uses-permission android:name="android.permission.USE_BIOMETRIC"/>\n    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>\n    <uses-permission android:name="android.permission.RECORD_AUDIO"/>\n    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>\n    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MICROPHONE"/>\n    <uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>\n    <application android:allowBackup="false" android:fullBackupContent="false"');
  }
  // Ark: lets the app chosen in the share menu read the one file that's handed to it.
  if (flutter) {
    fs.mkdirSync(path.join(res, 'xml'), {recursive: true}); fs.writeFileSync(path.join(res, 'xml/shared.xml'), '<?xml version="1.0" encoding="utf-8"?>\n<paths><cache-path name="shared" path="shared/"/></paths>\n');
    change(at('android/app/src/main/AndroidManifest.xml'), '</application>', '    <provider android:name="androidx.core.content.FileProvider" android:authorities="${applicationId}.shared" android:exported="false" android:grantUriPermissions="true"><meta-data android:name="android.support.FILE_PROVIDER_PATHS" android:resource="@xml/shared"/></provider>\n    </application>');
  }
  // Ark: what keeps the microphone on while a recording is made.
  if (flutter) change(at('android/app/src/main/AndroidManifest.xml'), '</application>', '    <service android:name=".RecordingService" android:exported="false" android:foregroundServiceType="microphone"/>\n    </application>');
  // Ark: throws the update's file away as soon as it's in.
  if (flutter) change(at('android/app/src/main/AndroidManifest.xml'), '</application>', '    <receiver android:name=".Replaced" android:exported="false"><intent-filter><action android:name="android.intent.action.MY_PACKAGE_REPLACED"/></intent-filter></receiver>\n    </application>');
  // Ark: the reminder for the daily reading, and its little boat (Android shows only its shape).
  if (flutter) {
    change(at('android/app/src/main/AndroidManifest.xml'), '</application>', '    <receiver android:name=".Reminders" android:exported="false"><intent-filter>' + ['BOOT_COMPLETED', 'MY_PACKAGE_REPLACED', 'TIME_SET', 'TIMEZONE_CHANGED'].map(a => `<action android:name="android.intent.action.${a}"/>`).join('') + '</intent-filter></receiver>\n    </application>');
    fs.writeFileSync(path.join(res, 'drawable/ic_notice.xml'), '<?xml version="1.0" encoding="utf-8"?>\n<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24"><path android:fillColor="#FFFFFFFF" android:pathData="M11.4,3 L11.4,14.2 L5,12.4 Z M12.6,3 L19,12.4 L12.6,14.2 Z M2,11.6 L12,15.8 L22,11.6 L17.4,19.5 L6.6,19.5 Z"/></vector>\n');
  }
  // Signing: the private upload key when the build has it, else the public test key (installs, but never for a store).
  const test = {file: at('tool/test-key.bin'), pass: 'test-key', alias: 'test'}, key = process.env.KEYSTORE ? {file: process.env.KEYSTORE, pass: null, alias: process.env.KEYSTORE_ALIAS || 'upload'} : test;
  const pass = key.pass ? JSON.stringify(key.pass) : 'System.getenv("KEYSTORE_PASSWORD")';
  if (flutter) {
    const g = at('android/app/build.gradle.kts');
    change(g, /\n(\s*)buildTypes \{/, `\n    signingConfigs { create("ours") { storeFile = file(${JSON.stringify(key.file)}); storePassword = ${pass}; keyAlias = "${key.alias}"; keyPassword = ${pass} } }\n$1buildTypes {`);
    change(g, 'signingConfigs.getByName("debug")', 'signingConfigs.getByName("ours")');
    // Ark: what hears words in speech is large. Packed tight, and only for real phones: the computers that check the build
    // don't need it, apart from the one that checks just that (SOUND_TEST).
    const not = ['**/libsherpa-onnx-cxx-api.so', ...process.env.SOUND_TEST ? [] : ['x86_64', 'x86'].flatMap(a => ['libonnxruntime', 'libsherpa-onnx-c-api'].map(n => `**/${a}/${n}.so`))];
    change(g, /\n(\s*)buildTypes \{/, `\n    packaging { jniLibs { useLegacyPackaging = true; excludes += setOf(${not.map(n => JSON.stringify(n)).join(', ')}) } }\n$1buildTypes {`);
  } else {
    const g = at('android/app/build.gradle');
    change(g, /versionCode \d+/, `versionCode ${build}`); change(g, /versionName "[^"]*"/, `versionName "${version}"`);
    change(g, /\n(\s*)buildTypes \{\s*release \{/, `\n    signingConfigs { ours { storeFile file(${JSON.stringify(key.file)}); storePassword ${pass}; keyAlias "${key.alias}"; keyPassword ${pass} } }\n$1buildTypes {\n        release {\n            signingConfig signingConfigs.ours`);
  }
  console.log(`android ${version} (${build}), signed with the ${process.env.KEYSTORE ? 'upload' : 'public test'} key`);
} else if (what === 'ios') {
  const app = at(flutter ? 'ios/Runner' : 'ios/App/App'), icons = path.join(app, 'Assets.xcassets/AppIcon.appiconset');
  fs.rmSync(icons, {recursive: true}); fs.mkdirSync(icons); fs.copyFileSync(at('icons/app-1024.png'), path.join(icons, 'app.png'));
  fs.writeFileSync(path.join(icons, 'Contents.json'), JSON.stringify({images: [{idiom: 'universal', platform: 'ios', size: '1024x1024', filename: 'app.png'}], info: {author: 'xcode', version: 1}}));
  const plist = path.join(app, 'Info.plist');
  change(plist, /(<key>CFBundleDisplayName<\/key>\s*<string>)[^<]*/, `$1${project.name.replace(/&/g, '&amp;').replace(/</g, '&lt;')}`);
  // Ark: its own native part, what it's allowed for, and the files it opens. Whether its encryption needs papers is asked by
  // App Store Connect, not claimed here (docs/IPHONE.md).
  if (flutter) {
    fs.copyFileSync(at('tool/AppDelegate.swift'), path.join(app, 'AppDelegate.swift'));
    const text = (k, v) => `\t<key>${k}</key>\n\t<string>${v}</string>\n`, list = all => `<array>${all.map(x => `<string>${x}</string>`).join('')}</array>`;
    // Kinds iOS doesn't know by itself. JW Library may have a name of its own for them, so Ark also takes any file that's sent to it.
    const kinds = [['jwlibrary', 'JW Library backup', 'public.zip-archive'], ['jwpub', 'JW Library publication', 'public.zip-archive'], ['arkcopy', 'Ark backup', 'public.data']];
    change(plist, /<\/dict>\s*<\/plist>/, [
      text('NSCameraUsageDescription', 'To take a photo for a study, or to read the code when you add a device.'),
      text('NSMicrophoneUsageDescription', 'To record talks and thoughts into your notes.'),
      text('NSFaceIDUsageDescription', 'To open Ark when you have locked it.'),
      '\t<key>UIBackgroundModes</key>\n\t' + list(['audio']) + '\n',
      '\t<key>LSSupportsOpeningDocumentsInPlace</key>\n\t<false/>\n',
      '\t<key>CFBundleDocumentTypes</key>\n\t<array>' + [['Backups and publications', 'Alternate', kinds.map(k => 'com.dingo.ark.' + k[0])], ['Files to read', 'Alternate', ['org.idpf.epub-container', 'com.adobe.pdf', 'org.openxmlformats.wordprocessingml.document', 'public.html', 'public.plain-text', 'public.data']]]
        .map(([n, rank, of]) => `<dict><key>CFBundleTypeName</key><string>${n}</string><key>CFBundleTypeRole</key><string>Viewer</string><key>LSHandlerRank</key><string>${rank}</string><key>LSItemContentTypes</key>${list(of)}</dict>`).join('') + '</array>\n',
      '\t<key>UTImportedTypeDeclarations</key>\n\t<array>' + kinds.map(([end, n, as]) => `<dict><key>UTTypeIdentifier</key><string>com.dingo.ark.${end}</string><key>UTTypeDescription</key><string>${n}</string><key>UTTypeConformsTo</key>${list([as])}<key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key>${list([end])}</dict></dict>`).join('') + '</array>\n',
    ].join('') + '</dict>\n</plist>');
    // The opening screen: our colour, then the app.
    const rgb = [1, 3, 5].map(i => (parseInt(project.colour.slice(i, i + 2), 16) / 255).toFixed(4));
    change(path.join(app, 'Base.lproj/LaunchScreen.storyboard'), /<color key="backgroundColor"[^>]*\/>/, `<color key="backgroundColor" red="${rgb[0]}" green="${rgb[1]}" blue="${rgb[2]}" alpha="1" colorSpace="custom" customColorSpace="sRGB"/>`);
    // The same colour for the cover over a locked Ark.
    const ground = path.join(app, 'Assets.xcassets/Ground.colorset'); fs.mkdirSync(ground, {recursive: true});
    fs.writeFileSync(path.join(ground, 'Contents.json'), JSON.stringify({colors: [{idiom: 'universal', color: {'color-space': 'srgb', components: {red: rgb[0], green: rgb[1], blue: rgb[2], alpha: '1.000'}}}], info: {author: 'xcode', version: 1}}));
  }
  const pbx = at(flutter ? 'ios/Runner.xcodeproj/project.pbxproj' : 'ios/App/App.xcodeproj/project.pbxproj');
  if (!flutter) { change(pbx, /MARKETING_VERSION = [^;]+;/g, `MARKETING_VERSION = ${version};`); change(pbx, /CURRENT_PROJECT_VERSION = [^;]+;/g, `CURRENT_PROJECT_VERSION = ${build};`); }
  console.log(`ios ${version} (${build})`);
} else throw Error('android or ios?');
