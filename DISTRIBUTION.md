# RingMyMac Distribution Guide

## Overview

- **Initial purchase**: Ko-fi ($1 digital product)
- **Updates**: Free forever, auto-delivered via GitHub Releases
- **Anti-piracy**: None (not worth it at $1)

---

## 1. One-Time Setup

### GitHub Repository

1. Create a **public** repo (e.g. `yourusername/ringmymac`)
2. Update `Sources/RingMyMac/UpdateChecker.swift`:
   ```swift
   static let repoOwner = "yourusername"
   static let repoName = "ringmymac"
   ```
3. Push the code

### Ko-fi

1. Go to [ko-fi.com](https://ko-fi.com) → Sign up
2. Go to **Shop** → **Add a product** → **Digital Item**
3. Title: "RingMyMac"
4. Price: $1.00
5. Description: "Fake incoming call for your Mac. Knock on your MacBook to trigger a realistic FaceTime or Teams call notification."
6. Upload the `RingMyMac.zip` file (see build steps below)
7. Publish → copy your Ko-fi product link

---

## 2. Building a Release

Run these commands from the project directory (`/Users/zeve/Desktop/slap-mac`):

```bash
# 1. Set version (update the version string)
VERSION="1.0.0"

# 2. Build release binary
swift build -c release

# 3. Create .app bundle
rm -rf RingMyMac.app
mkdir -p RingMyMac.app/Contents/MacOS RingMyMac.app/Contents/Resources

cp .build/release/RingMyMac RingMyMac.app/Contents/MacOS/RingMyMac
cp -r .build/arm64-apple-macosx/release/RingMyMac_RingMyMac.bundle RingMyMac.app/Contents/Resources/

cat > RingMyMac.app/Contents/Info.plist << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>RingMyMac</string>
    <key>CFBundleIdentifier</key>
    <string>com.ringmymac.app</string>
    <key>CFBundleName</key>
    <string>RingMyMac</string>
    <key>CFBundleVersion</key>
    <string>$VERSION</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
</dict>
</plist>
EOF

# 4. Ad-hoc sign
codesign -s - -f --deep RingMyMac.app

# 5. Zip for distribution
rm -f RingMyMac.zip
zip -r RingMyMac.zip RingMyMac.app
```

---

## 3. Publishing a Release

### First release

```bash
# Create GitHub release with the zip attached
gh release create v$VERSION RingMyMac.zip \
  --title "RingMyMac v$VERSION" \
  --notes "Initial release"
```

Then upload the same `RingMyMac.zip` to Ko-fi.

### Subsequent updates

```bash
# Build new version (repeat step 2 with new VERSION)
# Then create GitHub release
gh release create v$VERSION RingMyMac.zip \
  --title "RingMyMac v$VERSION" \
  --notes "What changed in this version"
```

- GitHub Release: the auto-updater picks this up automatically
- Ko-fi: update the uploaded zip file so new buyers get latest version
- Existing users get updates for free via the in-app updater

---

## 4. How Auto-Updates Work

1. On launch, app queries `https://api.github.com/repos/OWNER/REPO/releases/latest`
2. Compares `tag_name` (e.g. `v1.1.0`) against `CFBundleShortVersionString`
3. If newer: shows "Update Available" alert
4. User clicks "Update Now" → downloads .zip → extracts → replaces .app → relaunches
5. Checks at most once per day (silent). Manual check via menu bar or settings.

---

## 5. Pricing Notes

At $1 on Ko-fi:
- Ko-fi fee: **$0.00** (0% platform fee)
- Stripe processing: **~$0.33** (2.9% + $0.30)
- **You keep: ~$0.67**

Consider "pay what you want" with $1 minimum — many people pay $3-5.

---

## 6. Requirements

- macOS 13.0+ (Ventura or later)
- Apple Silicon recommended (for knock detection via accelerometer)
- Intel Macs: app works but knock detection unavailable (manual trigger only)
