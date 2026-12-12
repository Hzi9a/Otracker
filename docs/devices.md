# Devices and on-device builds

## What runs Otracker

- iPhone 8 Plus and every other arm64 iPhone/iPad.
- iOS 15.0 or newer.
- A jailbreak or an unsigned-app loader. The app has no App Store
  entitlements and talks HTTP to a server you own, so it is not an App Store
  app.

On an iPhone 8 Plus the newest iOS is 16.7.x. That version is covered by
palera1n (rootless or roothide). TrollStore 2 covers arm64 devices up to
16.6.1 and 17.0, so a phone on 16.7.x should use palera1n plus the `.deb`, or
re-sign the IPA with a free Apple ID.

## Install matrix

| Installer | File | Notes |
| --- | --- | --- |
| TrollStore | `Otracker.ipa` | Permanent, no re-signing. |
| Sideloadly / AltStore | `Otracker.ipa` | Free Apple ID re-signs every 7 days. |
| palera1n / Dopamine rootless | `Otracker-rootless.deb` | Sileo or Filza, then `uicache`. |
| roothide bootstrap | `Otracker-roothide.deb` | App goes to `/Applications`. |
| FridaCodeManager / Nyxian | `Otracker-fcm.zip` | Compiles on the device. |

## FridaCodeManager findings

FridaCodeManager (FCM) is an on-device IDE that compiles Swift, Objective-C,
and C apps with a bundled iOS SDK, then signs and installs the result with
`ldid`. The project is officially deprecated and points to
[Nyxian](https://github.com/seanistethered/NyxianProject).

What matters for Otracker:

- FCM supports rootless and roothide jailbreaks on iOS 15.0 to 18.3.1, and
  partially supports TrollStore on 15.0 to 17.6.1.
- It needs `swift`, `clang-14`, `ldid`, and `git` on the device. Its app
  package depends on those tools.
- An FCM project is a folder with the Swift sources at the root,
  `Resources/Info.plist`, `Resources/DontTouchMe.plist`, an
  `entitlements.plist`, and optional resources such as `AppIcon.png`.
- The bundled SDK is iPhoneOS 15.6. Otracker's deployment target is iOS 15.0,
  so it compiles against that SDK.

Every tagged release includes `Otracker-fcm.zip`, already assembled in that
format. Import it in FCM, build, and install. The toolchain is experimental;
use the IPA or deb for a daily driver.

To build the zip yourself:

```sh
sh scripts/make-fcm-project.sh
```

## Notes for jailbroken installs

- The app bundle is ad-hoc signed with `platform-application`,
  `application-identifier`, and `keychain-access-groups` entitlements so the
  keychain works without a provisioning profile.
- If your installer replaces entitlements, the keychain write can fail and the
  password will have to be re-entered after a relaunch. Use an installer that
  keeps the app's entitlements when possible.
- Local notifications do not need a push certificate.
- Background refresh is opportunistic. iOS decides when it runs, and a
  jailbreak does not change that for a normal app process.
