---
description: Install and run the Smart Attendance app on a connected Android phone via USB
---

# Deploy to Android Phone via USB

This workflow installs the Smart Attendance Flutter app on a physical Android phone connected via USB cable.

## Prerequisites

- **Flutter SDK** installed and on your system PATH
- **USB cable** connecting your Android phone to your computer
- **Developer Mode & USB Debugging** enabled on the phone (see Step 2 below if not)

## Quick Run (Automated Script)

The project includes a PowerShell script that automates the entire process:

```powershell
# From the project root (c:\Users\HP\Desktop\ATTENDANCE)
.\deploy_to_phone.ps1
```

### Script Options

| Flag           | Description                              |
|----------------|------------------------------------------|
| `-SkipBuild`   | Skip the APK build and reuse the last built APK |
| `-DebugMode`   | Build a debug APK instead of release     |

Example:
```powershell
.\deploy_to_phone.ps1 -DebugMode
.\deploy_to_phone.ps1 -SkipBuild
```

The script will:
1. Check if ADB is installed (auto-installs Platform Tools if missing)
2. Detect connected Android devices
3. Build the APK via `flutter build apk`
4. Install the APK on the device
5. Launch the app automatically

---

## Manual Steps (if you prefer doing it yourself)

### Step 1 — Install ADB

// turbo
```powershell
# Check if ADB is already available
adb version
```

If ADB is not found, download Android SDK Platform Tools:
1. Go to https://developer.android.com/tools/releases/platform-tools
2. Download the Windows ZIP
3. Extract to a folder (e.g. `C:\Users\HP\android-platform-tools\platform-tools`)
4. Add that folder to your system PATH

### Step 2 — Enable USB Debugging on Your Phone

1. Open **Settings** > **About Phone**
2. Tap **Build Number** 7 times to enable Developer Mode
3. Go back to **Settings** > **Developer Options**
4. Enable **USB Debugging**
5. Connect the phone via USB
6. When the popup appears on your phone, tap **Allow** to authorize USB debugging

### Step 3 — Verify Device Connection

// turbo
```powershell
adb devices
```

You should see output like:
```
List of devices attached
XXXXXXXX    device
```

If the status says `unauthorized`, check your phone for the "Allow USB Debugging?" popup.

### Step 4 — Build the APK

// turbo
```powershell
cd c:\Users\HP\Desktop\ATTENDANCE\frontend
flutter pub get
flutter build apk --release
```

The APK will be at:
`frontend\build\app\outputs\flutter-apk\app-release.apk`

### Step 5 — Install the APK

// turbo
```powershell
adb install -r c:\Users\HP\Desktop\ATTENDANCE\frontend\build\app\outputs\flutter-apk\app-release.apk
```

### Step 6 — Launch the App

// turbo
```powershell
adb shell am start -n com.example.smart_attendance/com.example.smart_attendance.MainActivity
```

---

## Troubleshooting

| Problem | Solution |
|---------|----------|
| `adb` not recognized | Install Platform Tools and add to PATH, or run `deploy_to_phone.ps1` which auto-installs |
| No device listed | Check USB cable, ensure USB Debugging is ON, try a different USB port |
| Device shows `unauthorized` | Tap "Allow" on the USB debugging popup on your phone |
| Build fails | Run `flutter doctor` and fix any issues, ensure Java 17+ is installed |
| Install fails with `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | Uninstall the app from the phone first, then retry |
| Install fails with `INSTALL_FAILED_INSUFFICIENT_STORAGE` | Free up storage on the phone |
| App doesn't launch | Open the app manually from the phone's app drawer |
