# K-Share: project documentation and handover
Updated 31 Dec 2026. Read all of this, then inspect the repo before changing anything.

## 1. The product
K-Share, by Kainuwa Digital Africa Ltd. Tagline: "Share Anything. Anywhere Nearby."
Fast, secure, direct file sharing on a local network or hotspot. No internet, cloud or backend.
Top priority: file transfer speed. Current focus: Android to Android.
Later: Windows, Linux, macOS (Flutter desktop) and browser clients.

## 2. How to work with the owner
- Works only on an Android phone with K-Git Studio; builds run in GitHub Actions
- Repo github.com/iam4all26/K-Share, branch main, package com.kainuwa.kshare
- No terminal, no local SDK, no Termux. Give complete replacement files with exact paths (a zip is fine)
- Do not rewrite .github/workflows/kgit_build.yml unless asked. It generates android/, takes permissions from app_permissions.txt and the name from app_name.txt. Custom workflows need another file name
- Use assets/icon/app_icon.png as the icon; never redraw it
- No emojis in replies or UI. Be economical with AI usage. Update this file with every change
- Never ask for tokens, keys or passwords. Never claim untested work was tested
- Use stable, compatible dependencies

## 3. Current state (version 1.7.0+8, delivered as k-share-phase8.zip; UI and QR not yet built or tested)
Files: lib/main.dart (Home, HostPage, JoinPage, SharePage), lib/transfer.dart (Link class, protocol, discovery), pubspec.yaml, app_permissions.txt.
Dependencies: permission_handler, wakelock_plus, qr_flutter, mobile_scanner. lib/scan.dart: QR scanner.
QR content: {"app":"kshare","ip":[...],"code":"123456"}; manual code and IP still work.

Built features:
- Receive shows a 6 digit code and IP; the other phone finds it or types the IP; receiver approves
- One connection, both phones send and receive; shows Connected and hides the inputs
- File browser with sizes, multi-select, select all, folder sending
- Progress, speed, cancel (auto reconnect), disconnect, screen kept awake
- Saves to internal storage K-Share/ with kshare-images, -videos, -audio, -documents, -zips, -apks, -others, and kshare-folders (sent folders keep structure)

Testing: the owner has built the app and sent files successfully. Not each feature has been confirmed individually (two-way at once, cancel, folder grouping).

Speed: 1.0 to 1.3 MB/s with a 100 MB file. Xender on the same phones was about the same, so the old phones or their Wi-Fi link are probably the limit. Retest on newer phones with a 5 GHz hotspot before tuning.

## 4. Protocol (port 45870, TCP)
- Discovery: joiner probes its /24 subnet with line {"probe":true}; host replies KSHARE
- Joiner sends line {"code":"123456"}; host replies BADCODE, NO or OK
- Then frames both ways: 1 type byte, 4 byte big-endian length, body
  1 = JSON [{"n":relative path,"s":bytes}], 2 = data (1 MB), 3 = batch received, 4 = goodbye
- Approved IP reconnects without a prompt; 5 wrong codes stops hosting

## 5. UI design
Done in 1.6.0+7: gradient theme and restyled Home, Receive, Connect and Share (file icons, ring progress).
Not done: splash, category tiles, bottom navigation, Transfer, History, Settings, Hotspot and Connection Methods screens. Add each only when it works; no placeholder data.
Brand: purple #7351FF, gold #F6C101, white, dark #0B0B14. Premium, rounded, purple led; dark theme first, light theme later; not the default Flutter look. The owner has a 10 screen mock-up image and logo art: ask for them, or find them in docs/ if added.

Screens in the mock-up:
1. Splash: logo, "K-Share", tagline, "Kainuwa Digital Africa"
2. Home: device name and status card; large Send (purple) and Receive (gold); Nearby Devices and History tiles; "1 device nearby" banner; recent activity; bottom bar Home, Nearby, Transfers, History, Settings
3. Receive: white card with QR, connection code, device name, IP:port; hint; Cancel
4. Send: "Select Files to Share", browse files or folders; tiles with counts for Images, Videos, Audio, Documents, APKs, More; Next
5. Nearby Devices: radar header, device list with OS icon and Connect; "Try entering IP address"
6. Transfer: circular progress percent, file, size done, speed, time left, speed graph, Pause and Cancel
7. History: All, Sent, Received tabs; thumbnail, size, time
8. Settings: device name, download location, connection preferences, security, notifications, storage, about
9. Hotspot Mode: illustration, Turn On Hotspot, View Instructions
10. Connection Methods: scan QR, enter code, enter IP, pairing password

The design must keep working behaviour: after connecting, both phones send and receive, and connection inputs stay hidden.

## 6. Remaining work, in order
1. Build and check 1.7.0+8, then finish the remaining mock-up screens
2. Device names (currently only IPs), time left, history (SQLite)
3. Category pickers, including installed apps as APKs
4. Speed tests on newer phones; if behind Xender, try parallel TCP streams and a WifiLock
5. Foreground service for background transfers (needs native Android code the workflow does not yet provide)
6. Pairing password, pause and resume
7. Encryption (TLS) and SHA-256; measure speed cost
8. Settings, hotspot help, light theme, multiple receivers
9. Desktop and browser clients (browser cannot run a local server; browser receiving may need WebRTC)
10. Play Store release

## 7. Known limits
- Traffic is not encrypted and has no checksum: use a trusted hotspot
- Both apps must stay open; no resume; empty folders and hidden files are skipped
- Android 11+ is the target; Android 10 may refuse file access
- MANAGE_EXTERNAL_STORAGE needs Google Play approval

## 8. New owner requirements (31 Dec 2026, do these next, in this order)
1. Theme setting: Light, Dark and System (default System). Save the choice. Replace hard-coded dark colours with theme colours
2. Main screen is a categorised file library, not two big Send/Receive buttons: tabs for Apps, Videos (also grouped by folder), Photos, Audio, Documents, Files (current browser)
3. Send and Receive become floating buttons
4. Selection stays across tabs, with a bar showing count and size
5. Xender is only a reference for organisation. Do not copy its look or branding; keep the K-Share purple and gold identity
Notes: Apps tab needs installed app list and APK paths (needs a plugin or native code, check package visibility rules). Media tabs can scan storage using the existing all-files permission.

Status of section 8 (version 1.8.0+9, k-share-phase9.zip, NOT built or tested):
- Done: System/Light/Dark saved (menu on main screen); main screen is lib/home.dart with Videos (by folder), Photos, Audio, Docs, Files tabs; floating Send and Receive; selection across tabs; SharePage removed
- Left: Apps tab (installed APKs), thumbnails, checking light theme contrast

Version 1.9.0+10 (k-share-phase10.zip, NOT built or tested):
- Apps tab and photo/video thumbnails added; own Java plugin in plugins/kshare_apps (launcher apps only, no system apps)
- Split APK apps are listed but disabled (sending base.apk alone would not install)
- Left: split APK support, checking light theme contrast

## 9. Current design work (owner's mock-ups: add them to docs/ as the reference)
Tagline is now "Share More. Faster. Anywhere."
Stage 1, version 2.0.0+11 (k-share-phase11.zip, NOT built or tested): library.dart (scan, selection), widgets.dart (SendBar, ring), category.dart (photo grid by date, albums, video cards, folders, apps grid, sort, search), home.dart (tiles, storage card, Home/Transfer/More, Files)
Stage 2: History tab (needs saved records), Sending/Receiving screens with per-file progress and time left, Transfer Complete and Connected screens
Stage 3: tabbed Send and Receive screens, Hotspot Help with Open Settings, Settings list, video duration, light and dark polish
Do not add without real logic: cloud, accounts/email, language, auto receive, "secure" claims (traffic is not encrypted)

Stage 2 done, version 2.1.0+12 (k-share-phase12.zip, NOT built or tested): lib/screens.dart (Sending/Receiving with per-file bar and time left, Transfer Complete, Connected, History saved in shared_preferences)
Not supported: pause/resume, opening a file from History (only lists files)
Next: stage 3

Stage 3 done, version 2.2.0+13 (k-share-phase13.zip, NOT built or tested): lib/connect.dart (tabbed Send and Receive, copy buttons), lib/settings.dart (Settings, Hotspot Help with Open Settings), video durations
Next: build and test on two phones, fix errors, compare screens with the owner's mock-ups; then open files from History, device names, background transfer, encryption

Version 2.3.0+14 (k-share-phase14.zip, NOT built or tested), from owner feedback that it looked like default Flutter:
- Poppins font (assets/fonts, OFL), white light background, lib/ui.dart (purple bubble header, pill tabs, floating Send/Receive)
- No back arrows anywhere (system back works); no tick marks in tabs
- One swipeable Library screen (Apps 5 per row, Photos, Albums, Videos, Folders, Music, Documents, Files); swipeable Send, Receive, History
- Home: no logo; storage card with colour breakdown by type, or an Allow access card
Owner's standard: must not look like stock Flutter; use own judgement on design

Version 2.3.1+15 (k-share-phase15.zip, NOT built or tested)
- Owner tested 2.3.0 and likes the design; keep this look
- Fixed white list titles in light mode; storage card shows cached figures at once and scans after

Version 2.4.0+16 (k-share-phase16.zip, NOT built or tested)
- Video list: square thumbnail left, details right
- lib/viewer.dart: swipeable photo viewer with zoom; video and audio player (video_player) with seek, previous, next
- Tap opens media; circle or long press selects
- Not done: background audio, fullscreen landscape video, document viewer

Version 2.5.0+17 (k-share-phase17.zip, NOT built or tested). Owner confirmed 2.4.0 works.
- File type icons; Documents has type tabs (All, PDF, Word, Excel, Slides, Text, ZIP, APK)
- Documents and History open in phone apps; APKs open the installer (FileProvider in plugins/kshare_apps)
- No Allow prompt (owner's choice; the 6 digit code is the only gate) and no Connected screen: vibrate, then Library
- REQUEST_INSTALL_PACKAGES needs Google Play justification before release

Version 2.6.0+18 (k-share-phase18.zip, NOT built or tested). Owner confirmed 2.5.0 works.
- Connect to PC: lib/web.dart (HTTP server on 45871, runs only while that screen is open) and lib/web_page.dart (browser page)
- Routes, all but / need ?code=: /list, /get?i=, POST /up?name= (raw body), /done; 5 wrong codes stops it
- Plain HTTP, no encryption. No resume
- Next: test on a PC, then a native desktop app if wanted

Version 2.6.1+19 (k-share-phase19.zip, NOT built or tested). Owner confirmed PC sharing works.
- Selected folders download on the PC as one zip (lib/zip.dart, stored, streamed; falls back to single files above 4 GB or 65535 files)
- Hidden files and empty folders are not included

Version 2.6.2+20 (k-share-phase20.zip, NOT built or tested). Owner saw lag on a phone with 20,000+ images.
- lib/thumb.dart: thumbnail queue (3 at a time, newest first, off-screen dropped, 500 in memory)
- Photo and video thumbnails made natively at small size with a disk cache
- Sorted lists and date groups are cached; one update for Select all; fewer rebuilds during the first scan

Version 2.6.3+21 (k-share-phase21.zip): fixed the 2.6.2 build error (Thumb renamed to FileThumb, clashed with Flutter). Not yet built.

Version 2.7.0+22 (k-share-phase22.zip, NOT built or tested)
- Background transfer: TransferService (foreground, dataSync, wake and Wi-Fi locks) runs while connected to a phone or PC; lib/background.dart
- Swiping the app away from recents, or backing out of the Home screen, may still end the connection
- Next: resume, encryption, Play Store preparation

Version 2.7.1+23 (k-share-phase23.zip, NOT built or tested): red warnings before Cancel, Disconnect, closing from Home while connected, and leaving Connect to PC after a computer joined. Includes 2.7.0 background transfer.
