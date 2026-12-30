#!/bin/bash
# Test + build + cài Gõ Việt vào /Applications rồi mở.
# ./build.sh release = chỉ đóng gói build/GoViet.zip (chạy cả Apple Silicon lẫn Intel) để đưa lên GitHub Releases
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build

swiftc Sources/Telex.swift Sources/Composer.swift Tests/main.swift -o build/telex-test && build/telex-test

APP=build/GoViet.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
SRC=(Sources/Telex.swift Sources/Badge.swift Sources/JIS.swift Sources/IM.swift Sources/main.swift)
for ARCH in arm64 x86_64; do
  swiftc -O -target $ARCH-apple-macos13 "${SRC[@]}" -o build/GoViet-$ARCH
done
lipo -create build/GoViet-arm64 build/GoViet-x86_64 -output "$APP/Contents/MacOS/GoViet"
rm build/GoViet-arm64 build/GoViet-x86_64
cp Info.plist "$APP/Contents/"
mkdir -p "$APP/Contents/Resources" && cp "Resources/GoViet JIS.keylayout" "$APP/Contents/Resources/"  # sinh bằng tools/keylayout.swift
# Ký bằng chứng chỉ tự ký cố định để macOS giữ quyền Accessibility qua các lần build (ký ad-hoc thì mỗi bản build bị coi là app mới)
CERT="GoViet Local Signing"
if ! security find-certificate -c "$CERT" >/dev/null 2>&1; then
  T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
  openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj "/CN=$CERT" \
    -addext "keyUsage=critical,digitalSignature" -addext "extendedKeyUsage=critical,codeSigning" \
    -keyout "$T/key.pem" -out "$T/cert.pem" 2>/dev/null
  openssl pkcs12 -export -inkey "$T/key.pem" -in "$T/cert.pem" -out "$T/id.p12" -passout pass:goviet
  security import "$T/id.p12" -k ~/Library/Keychains/login.keychain-db -P goviet -T /usr/bin/codesign
  echo "Đã tạo chứng chỉ \"$CERT\" trong login keychain"
fi
# bộ gõ hệ thống, nằm trong Resources để app thanh menu tự cài vào ~/Library/Input Methods
IM="$APP/Contents/Resources/GoVietIM.app"
mkdir -p "$IM/Contents/MacOS" "$IM/Contents/Resources"
for ARCH in arm64 x86_64; do
  swiftc -O -target $ARCH-apple-macos13 Sources/Telex.swift Sources/Composer.swift IM/main.swift -o build/GoVietIM-$ARCH
done
lipo -create build/GoVietIM-arm64 build/GoVietIM-x86_64 -output "$IM/Contents/MacOS/GoVietIM"
rm build/GoVietIM-arm64 build/GoVietIM-x86_64
cp IM/Info.plist "$IM/Contents/" && cp -R IM/menu.tiff IM/en.lproj IM/vi.lproj "$IM/Contents/Resources/"  # icon sinh bằng tools/icon.swift
codesign --force -s "$CERT" "$IM"
codesign --force -s "$CERT" "$APP"

if [ "${1:-}" = release ]; then
  rm -f build/GoViet.zip
  ditto -c -k --keepParent "$APP" build/GoViet.zip  # ditto giữ nguyên chữ ký khi nén
  rm -rf "$APP"
  echo "Xong: build/GoViet.zip"
  exit 0
fi

pkill -x GoViet || true
while pgrep -x GoViet >/dev/null; do sleep 0.2; done  # bản cũ chưa thoát thì bản mới tự tắt (chặn 2 bản)
rm -rf /Applications/GoViet.app
mv "$APP" /Applications/  # không để lại bản thứ 2 trong build/ (dễ mở nhầm)
open /Applications/GoViet.app 2>/dev/null || { sleep 1; open /Applications/GoViet.app; }  # LaunchServices đôi khi chưa kịp nhận bản vừa chép vào
echo "Xong: /Applications/GoViet.app"
