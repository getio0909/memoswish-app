#!/bin/sh
set -eu
# Apple 构建保持 POSIX shell，空值与新旧共存也在资源复制前拒绝。
for legacy_suffix in EDITION NAMESPACE CALLBACK_SCHEME DISPLAY_NAME; do
  case "$legacy_suffix" in
    EDITION) legacy_present=${LEARNTOK_EDITION+x} ;;
    NAMESPACE) legacy_present=${LEARNTOK_NAMESPACE+x} ;;
    CALLBACK_SCHEME) legacy_present=${LEARNTOK_CALLBACK_SCHEME+x} ;;
    DISPLAY_NAME) legacy_present=${LEARNTOK_DISPLAY_NAME+x} ;;
  esac
  if [ "$legacy_present" = x ]; then
    printf 'Legacy environment variable LEARNTOK_%s is unsupported. Use MEMOSWISH_%s.\n' "$legacy_suffix" "$legacy_suffix" >&2
    exit 1
  fi
done
# 构建配置选择发行身份，资源由 ARB 生成后复制，失败时中止构建。
case "$MEMOSWISH_EDITION" in community|commercial) ;; *) echo 'Invalid edition for localized product name' >&2; exit 1 ;; esac
for locale in en zh-Hans; do
  destination="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/$locale.lproj"
  mkdir -p "$destination"
  cp "$SRCROOT/Runner/Brand/$MEMOSWISH_EDITION/$locale.lproj/InfoPlist.strings" "$destination/InfoPlist.strings"
done
