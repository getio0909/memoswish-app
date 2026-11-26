#!/usr/bin/env bash
set -euo pipefail
if [[ ${1:-} == --help ]]; then
  echo 'Usage: test_background_picker.sh'
  exit 0
fi
if [[ -z ${ANDROID_HOME:-} || ! -d ${ANDROID_HOME:-} ]]; then
  echo 'MISSING prerequisite: ANDROID_HOME must point to an installed Android SDK. Picker JVM tests NOT RUN.' >&2
  exit 1
fi
if [[ -n ${JAVA_HOME:-} ]]; then
  [[ -x $JAVA_HOME/bin/java ]] || { echo 'MISSING prerequisite: JAVA_HOME must provide bin/java. Picker JVM tests NOT RUN.' >&2; exit 1; }
elif ! command -v java >/dev/null; then
  echo 'MISSING prerequisite: Java on PATH or JAVA_HOME. Picker JVM tests NOT RUN.' >&2
  exit 1
fi
tool_dir=$(cd "$(dirname "$0")" && pwd)
cd "$tool_dir/../android"
exec "${GRADLE:-./gradlew}" :app:testCommunityDebugUnitTest :app:testCommercialDebugUnitTest \
    --tests com.memoswish.app.BackgroundPickerStateTest \
    --tests com.memoswish.app.BackgroundPickerResultTest
