#!/bin/sh
# The sound test on a phone the build made (build.yml, sound-android). If it gets
# stuck, this says where: what the system wrote, and what each thread was doing.
(while true; do adb shell pm grant com.dingo.ark android.permission.RECORD_AUDIO 2>/dev/null; sleep 1; done) &
grant=$!
(sleep 150; adb shell 'run-as com.dingo.ark kill -3 $(pidof com.dingo.ark)') &
look=$!
timeout 900 flutter test integration_test/sound_test.dart -d emulator-5554 --reporter expanded
code=$?
kill $grant $look 2>/dev/null
if [ $code != 0 ]; then
  echo "== What the system wrote"
  adb logcat -d | grep -iE "ark|codec|c2\.|extractor|AndroidRuntime|sound" | tail -150
  echo "== The threads"
  adb root; sleep 5
  adb shell 'cat /data/anr/* 2>/dev/null' | grep -A32 -E '^"(sound|main|1\.ui|DartWorker)' | head -200
fi
exit $code
