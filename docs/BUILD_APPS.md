# Apps of your own

The Hopernova apps in the stores only play on Hopernova's server. For phones that play on
yours, build your own app: the same game with your server, your name and your icon. You change
settings, not code.

**You may not need one.** The browser game on your server works on Android and iPhone, and can
be put on the home screen. Apps start faster and work without the internet.

**It will not sound like the official app.** This repository has simple stand-in sounds, since the
official ones may not be shared as separate files. [SOUNDS.md](SOUNDS.md) shows how to make a
similar set; put it in before you build, in a private copy of the repository.

First have a [server](SELF_HOSTING.md) with HTTPS (any mode but `lan`).

## The settings

| Setting | Example | |
|---|---|---|
| `HOPERNOVA_SERVER` | `wss://play.example.org/ws` | Built into the app; it cannot be changed later on the phone |
| `HOPERNOVA_PLAY_URL` | `https://play.example.org/` | Optional: the lobby then offers a link, so friends can join in a browser |
| `APP_NAME` | `My Star Game` | Not "Hopernova": the name and icon are [reserved](../LICENSE-ASSETS.md) |
| `APP_ID` | `org.example.mystargame` | Unique and permanent. Small letters, digits and dots; a domain you own, backwards, is best |
| `APP_VERSION` | `1.0.0` | Optional |

**Icon.** Replace these with your own, same names and sizes: `icons/icon_1024.png` (iPhone; no
transparency), `icons/icon_192.png`, `icons/adaptive_fg_432.png` and `icons/adaptive_bg_432.png`
(Android: the picture, with a wide margin, and what is behind it), `icons/icon_512.png` and `icon.svg`.
For an app that only your family gets, you can leave them.

## Android, built by GitHub

Nothing to install. You need a free GitHub account.

1. **Fork** this repository, and in your fork open *Actions* and enable workflows.
2. *Settings → Secrets and variables → Actions → Variables*: add the settings above.
3. **A signing key**, once. A phone accepts an update only if the same key signed it. On a
   computer with Java and the [GitHub command line](https://cli.github.com/), in your fork's
   checkout: `tools/make-android-key.sh --github`. It makes the key, stores it as two secrets in
   your fork and leaves a copy on your computer: **back that folder up**. To only try things,
   skip this step; every build then gets a throw-away key, and you must uninstall before updating.
4. *Actions → Build Android app → Run workflow*. About 5 minutes.
5. Open the finished run and download **android-app**. The zip holds an `.apk`: send it to the
   phone, open it, and allow installing from that source.

Your fork is public: anybody signed in to GitHub can download what its runs build, and read your
server's address in it. The signing key stays secret. For a private app, use a private copy of the
repository instead of a fork. Before *Sync fork*, look at what changed: the new code runs with your
keys.

With the command line, steps 2, 4 and 5 are:

```bash
gh variable set APP_NAME --body "My Star Game"     # and the other settings
gh workflow run android-app.yml
gh run watch && gh run download --name android-app
```

The `.apk` runs on 64-bit phones with Android 7 or newer. Google Play wants an App Bundle instead: see below.

## iPhone, built by GitHub

Apple allows no app without its developer programme (99 US dollars a year). GitHub's Macs do
the rest; you need none. On a private copy, Mac minutes cost ten times the normal ones.

1. Fork, enable workflows and set the variables, as above. Put your own `icons/icon_1024.png`.
2. In [Apple's developer pages](https://developer.apple.com/account/resources/identifiers/list)
   register an **App ID** with exactly your `APP_ID`, no extra capabilities.
3. In [App Store Connect](https://appstoreconnect.apple.com/apps) make a **new app** with it.
4. *Users and Access → Integrations → App Store Connect API*: make a **team key** with the
   *Admin* role (needed to sign without a Mac), and download the `.p8` file. Apple gives it once.
5. In your fork: *Settings → Environments → New environment*, named `testflight`, limited to
   your main branch, with four **secrets**:
   `ASC_KEY_ID`, `ASC_ISSUER_ID` (both on that page), `ASC_KEY` (the whole text of the `.p8`
   file) and `APPLE_TEAM_ID` (developer.apple.com → Membership).
6. *Actions → iOS TestFlight → Run workflow*. The first job checks all of that and says which part
   is wrong. About 15 minutes later the build is in **TestFlight**; add your friends there.

The app is for iPhones with iOS 15 and an A12 chip (2018) or newer.

## On your own computer

Linux with [Godot 4.8](https://godotengine.org/download/archive/4.8-stable/) (Standard) and its
export templates; for Android also JDK 17 and the Android SDK (`platform-tools`,
`build-tools`), both set in Godot's editor settings.

```bash
cp app.env.example app.env        # and fill it in
tools/make-android-key.sh         # once; prints how to use the key

export GODOT_BIN=/path/to/godot ANDROID_SDK_ROOT=/path/to/sdk KEYSTORE_ALIAS=app
export KEYSTORE_PATH=~/.config/hopernova-app-key/app.keystore
export KEYSTORE_PASS_FILE=~/.config/hopernova-app-key/app.pass

tools/build-android.sh            # build/outputs/apk/release/hopernova-release.apk
tools/build-aab.sh                # for Google Play: build/outputs/bundle/release/
tools/build-ios.sh                # an Xcode project in build/ios/
```

Raise `APP_VERSION_CODE` with every update (GitHub's builds do it themselves). The scripts put
your settings into the build and leave the repository as it was.

## Publishing in a store

- Your own name, icon, texts and screenshots, and a privacy page of your own (your server has one
  at `/privacy.html`; read it and make it true for your app).
- The credits in the game must stay: they name the people and tools whose licences ask for it.

## Updates

Pull the changes into your fork (*Sync fork*), update the server first, then build again. A
server accepts older apps until it says otherwise, and then the app asks the player to update.
