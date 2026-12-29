#!/usr/bin/env bash
# 在只装了 Command Line Tools（没有完整 Xcode）的 macOS 上打包 MhxyHelper.app。
#
# `flutter build macos` 依赖 Xcode 的 xcodebuild / ibtool / actool，这里做等价的手工组装：
#   1. 复用 Flutter 自带的 `flutter assemble` 目标 release_macos_bundle_flutter_assets，
#      得到 AOT 的 App.framework、flutter_assets 和 FlutterMacOS.framework；
#   2. `macos/Runner` 模板依赖 MainMenu.xib（需要 ibtool 编译），改用 swiftc 编译一份
#      「纯代码构建菜单 + 窗口」的等价 Swift 入口；
#   3. 按 Xcode 模板的目录布局组装 .app，用模板的 Release.entitlements 做 ad-hoc 签名
#      （与模板里 CODE_SIGN_IDENTITY = "-" 一致），最后输出到 dist/。
#
# 用法：FLUTTER_BIN=/path/to/flutter tool/package_macos.sh（flutter 在 PATH 里时可省略）
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="MhxyHelper"
EXECUTABLE_NAME="MhxyHelper"
BUNDLE_ID="com.mhxyhelper.mhxyHelper"
MIN_MACOS="11.0"
ARCH="arm64"

FLUTTER_BIN="${FLUTTER_BIN:-${FLUTTER_ROOT:+$FLUTTER_ROOT/bin/flutter}}"
FLUTTER_BIN="${FLUTTER_BIN:-$(command -v flutter || true)}"
if [[ -z "$FLUTTER_BIN" || ! -x "$FLUTTER_BIN" ]]; then
  echo "找不到 flutter，请通过 FLUTTER_BIN=/path/to/flutter 指定" >&2
  exit 1
fi

for tool in swiftc codesign iconutil hdiutil xcrun ditto python3; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "缺少工具：$tool" >&2
    exit 1
  fi
done

SDK="$(xcrun --show-sdk-path)"
OUT="$ROOT/build/macos/Build/Products/Release"
DIST="$ROOT/dist"
APP="$DIST/$APP_NAME.app"

VERSION="$(awk '/^version:/ {print $2; exit}' "$ROOT/pubspec.yaml")"
BUILD_NAME="${VERSION%%+*}"
if [[ "$VERSION" == *+* ]]; then BUILD_NUMBER="${VERSION#*+}"; else BUILD_NUMBER="$BUILD_NAME"; fi

echo "==> 1/5 flutter assemble（release / $ARCH）"
mkdir -p "$OUT"
(cd "$ROOT" && "$FLUTTER_BIN" assemble --no-version-check \
  --output="$OUT/" \
  -dTargetPlatform=darwin \
  -dTargetFile=lib/main.dart \
  -dBuildMode=release \
  -dConfiguration=Release \
  -dDarwinArchs="$ARCH" \
  -dSdkRoot=macosx \
  -dSplitDebugInfo= \
  -dTreeShakeIcons=false \
  -dTrackWidgetCreation=true \
  -dDartObfuscation=false \
  -dAction=build \
  -dFrontendServerStarterPath= \
  --ExtraGenSnapshotOptions= \
  --DartDefines= \
  --ExtraFrontEndOptions= \
  -dSrcRoot="$ROOT/macos" \
  release_macos_bundle_flutter_assets)

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "==> 2/5 编译 Swift 原生入口"
cat > "$TMP/main.swift" <<'SWIFT'
import Cocoa
import FlutterMacOS

final class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}

func makeItem(_ title: String, _ action: Selector?, _ key: String = "") -> NSMenuItem {
  return NSMenuItem(title: title, action: action, keyEquivalent: key)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)

// 等价于模板 MainMenu.xib 的主菜单（nib 需要 Xcode 的 ibtool 编译，这里用代码搭建）。
let mainMenu = NSMenu()

let appMenuItem = NSMenuItem()
mainMenu.addItem(appMenuItem)
let appMenu = NSMenu(title: "MhxyHelper")
appMenu.addItem(makeItem("关于 MhxyHelper", Selector(("orderFrontStandardAboutPanel:"))))
appMenu.addItem(.separator())
appMenu.addItem(makeItem("隐藏 MhxyHelper", Selector(("hide:")), "h"))
let hideOthersItem = makeItem("隐藏其他", Selector(("hideOtherApplications:")), "h")
hideOthersItem.keyEquivalentModifierMask = [.command, .option]
appMenu.addItem(hideOthersItem)
appMenu.addItem(makeItem("显示全部", Selector(("unhideAllApplications:"))))
appMenu.addItem(.separator())
appMenu.addItem(makeItem("退出 MhxyHelper", Selector(("terminate:")), "q"))
appMenuItem.submenu = appMenu

let editMenuItem = NSMenuItem()
mainMenu.addItem(editMenuItem)
let editMenu = NSMenu(title: "编辑")
editMenu.addItem(makeItem("撤销", Selector(("undo:")), "z"))
editMenu.addItem(makeItem("重做", Selector(("redo:")), "Z"))
editMenu.addItem(.separator())
editMenu.addItem(makeItem("剪切", Selector(("cut:")), "x"))
editMenu.addItem(makeItem("复制", Selector(("copy:")), "c"))
editMenu.addItem(makeItem("粘贴", Selector(("paste:")), "v"))
editMenu.addItem(makeItem("粘贴并匹配样式", Selector(("pasteAsPlainText:")), "V"))
editMenu.addItem(makeItem("删除", Selector(("delete:"))))
editMenu.addItem(makeItem("全选", Selector(("selectAll:")), "a"))
editMenuItem.submenu = editMenu

let viewMenuItem = NSMenuItem()
mainMenu.addItem(viewMenuItem)
let viewMenu = NSMenu(title: "显示")
let fullScreenItem = makeItem("切换全屏", Selector(("toggleFullScreen:")), "f")
fullScreenItem.keyEquivalentModifierMask = [.control, .command]
viewMenu.addItem(fullScreenItem)
viewMenuItem.submenu = viewMenu

let windowMenuItem = NSMenuItem()
mainMenu.addItem(windowMenuItem)
let windowMenu = NSMenu(title: "窗口")
windowMenu.addItem(makeItem("最小化", Selector(("performMiniaturize:")), "m"))
windowMenu.addItem(makeItem("缩放", Selector(("performZoom:"))))
windowMenu.addItem(.separator())
windowMenu.addItem(makeItem("前置全部窗口", Selector(("arrangeInFront:"))))
windowMenuItem.submenu = windowMenu
app.windowsMenu = windowMenu

app.mainMenu = mainMenu

// 窗口默认内容区 1280×800（与 Dart 端 1280×800 设计稿 1:1），屏幕较小时按可见区域收缩。
let visibleFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
let width = min(1280, max(960, visibleFrame.width - 80))
let height = min(800, max(600, visibleFrame.height - 80))
let window = NSWindow(
  contentRect: NSRect(x: 0, y: 0, width: width, height: height),
  styleMask: [.titled, .closable, .miniaturizable, .resizable],
  backing: .buffered,
  defer: false
)
window.title = "MhxyHelper"
window.isReleasedWhenClosed = false
window.contentMinSize = NSSize(width: 960, height: 600)

let flutterViewController = FlutterViewController()
window.contentViewController = flutterViewController
RegisterGeneratedPlugins(registry: flutterViewController)

let systemKeyTap = SystemKeyTap()
systemKeyTap.attach(messenger: flutterViewController.engine.binaryMessenger)
let inputSynth = InputSynth()
inputSynth.attach(messenger: flutterViewController.engine.binaryMessenger)
let windowOCR = WindowOCR()
windowOCR.attach(messenger: flutterViewController.engine.binaryMessenger)
let externalLink = ExternalLink()
externalLink.attach(messenger: flutterViewController.engine.binaryMessenger)
let windowMode = WindowModeBridge()
windowMode.attach(messenger: flutterViewController.engine.binaryMessenger, window: window)

window.center()
window.makeKeyAndOrderFront(nil)
if #available(macOS 14.0, *) {
  app.activate()
} else {
  app.activate(ignoringOtherApps: true)
}
app.run()
SWIFT

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"

xcrun swiftc \
  -O \
  -target "$ARCH-apple-macos$MIN_MACOS" \
  -sdk "$SDK" \
  -F "$OUT" \
  -framework FlutterMacOS \
  -framework Vision \
  -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
  "$TMP/main.swift" \
  "$ROOT/macos/Runner/SystemKeyTap.swift" \
  "$ROOT/macos/Runner/InputSynth.swift" \
  "$ROOT/macos/Runner/WindowOCR.swift" \
  "$ROOT/macos/Runner/ExternalLink.swift" \
  "$ROOT/macos/Runner/WindowMode.swift" \
  "$ROOT/macos/Flutter/GeneratedPluginRegistrant.swift" \
  -o "$APP/Contents/MacOS/$EXECUTABLE_NAME"

echo "==> 3/5 组装 .app"
ditto "$OUT/App.framework" "$APP/Contents/Frameworks/App.framework"
ditto "$OUT/FlutterMacOS.framework" "$APP/Contents/Frameworks/FlutterMacOS.framework"

ICONSET="$TMP/AppIcon.iconset"
mkdir -p "$ICONSET"
ICON_SRC="$ROOT/macos/Runner/Assets.xcassets/AppIcon.appiconset"
cp "$ICON_SRC/app_icon_16.png"   "$ICONSET/icon_16x16.png"
cp "$ICON_SRC/app_icon_32.png"   "$ICONSET/icon_16x16@2x.png"
cp "$ICON_SRC/app_icon_32.png"   "$ICONSET/icon_32x32.png"
cp "$ICON_SRC/app_icon_64.png"   "$ICONSET/icon_32x32@2x.png"
cp "$ICON_SRC/app_icon_128.png"  "$ICONSET/icon_128x128.png"
cp "$ICON_SRC/app_icon_256.png"  "$ICONSET/icon_128x128@2x.png"
cp "$ICON_SRC/app_icon_256.png"  "$ICONSET/icon_256x256.png"
cp "$ICON_SRC/app_icon_512.png"  "$ICONSET/icon_256x256@2x.png"
cp "$ICON_SRC/app_icon_512.png"  "$ICONSET/icon_512x512.png"
cp "$ICON_SRC/app_icon_1024.png" "$ICONSET/icon_512x512@2x.png"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

# 模板 Runner/Info.plist 的变量替换结果；不再声明 NSMainNibFile（窗口和菜单由 main.swift 创建）。
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleDisplayName</key>
	<string>$APP_NAME</string>
	<key>CFBundleExecutable</key>
	<string>$EXECUTABLE_NAME</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	<key>CFBundleIdentifier</key>
	<string>$BUNDLE_ID</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>$APP_NAME</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>$BUILD_NAME</string>
	<key>CFBundleVersion</key>
	<string>$BUILD_NUMBER</string>
	<key>LSMinimumSystemVersion</key>
	<string>$MIN_MACOS</string>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSHumanReadableCopyright</key>
	<string>Copyright © 2026 com.mhxyhelper. All rights reserved.</string>
	<key>NSPrincipalClass</key>
	<string>NSApplication</string>
</dict>
</plist>
PLIST
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "==> 4/5 ad-hoc 签名"
codesign --force --sign - "$APP/Contents/Frameworks/App.framework"
codesign --force --sign - "$APP/Contents/Frameworks/FlutterMacOS.framework"
codesign --force --sign - --entitlements "$ROOT/macos/Runner/Release.entitlements" "$APP"
codesign --verify --deep --strict "$APP"

echo "==> 5/5 打包 zip / dmg"
ZIP="$DIST/$APP_NAME-macOS-$ARCH.zip"
DMG="$DIST/$APP_NAME-macOS-$ARCH.dmg"
rm -f "$ZIP" "$DMG"
ditto -c -k --keepParent --norsrc --noextattr "$APP" "$ZIP"
STAGE="$TMP/dmg"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/$APP_NAME.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DMG"

echo "完成："
echo "  $APP"
ls -lh "$ZIP" "$DMG" | sed 's/^/  /'
