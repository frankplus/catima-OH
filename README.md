# Catima for OpenHarmony

A port of [Catima](https://github.com/CatimaLoyalty/Android), the open-source Android loyalty card wallet, to OpenHarmony and Oniro. It is written in ArkTS with ArkUI (state management V2) and runs on API 23.

| Android original | This port |
|---|---|
| <img src="screenshots/android-original.jpg" width="270" alt="Catima on Android"> | <img src="screenshots/port.jpg" width="270" alt="The port on an Oniro phone"> |

<img src="screenshots/cards.jpg" width="200" alt="The card list"> <img src="screenshots/groups.jpg" width="200" alt="Group tabs"> <img src="screenshots/card-menu.jpg" width="200" alt="A card and its menu"> <img src="screenshots/edit.jpg" width="200" alt="Adding a card">

<img src="screenshots/add-card.jpg" width="200" alt="Other ways to add a card"> <img src="screenshots/settings-dark.jpg" width="200" alt="Settings in dark mode">

## What it does

The port follows Catima 2.46.1 (commit `91b5909`):

- the card list in a grid, with search, sort (name, last used, expiry, balance, reversed), display options, an empty state and long-press multi-select;
- the card view as shown at the till: the header in the card's colour, the barcode drawn large with the card ID, full screen on a tap, the front and back photos, an info panel, previous and next card (also with the volume keys);
- adding and editing cards: name, note, card ID, barcode type picked from rendered previews, validity and expiry dates, balance, colour, front, back and icon photos;
- scanning a barcode with the camera (with the flashlight) or from an image in the gallery, adding a card with no barcode, and adding one from an Apple Wallet `.pkpass` file;
- favourites, archive, duplicate and delete;
- groups: tabs on the list, adding, renaming, deleting and reordering groups, and picking their cards;
- sharing a card as a link, and opening a shared card link or `.pkpass` file in the app;
- import and export: Catima zip backups (optionally password-protected), and imports from FidMe, Loyalty Card Keychain and Voucher Vault;
- the Settings page (theme, language, columns, brightness, keep screen on, volume keys) and the About page;
- the original's translations, and light and dark themes.

Unit tests cover the import and export formats (CSV, zip, Catima's own format).

## What differs from the original

Left out because OpenHarmony has no counterpart, or it was out of the port's scope:

- the home-screen widget and the launcher shortcut to a card (planned for later);
- showing a card over the lock screen, and pausing NFC while a card is shown: there is no public API for either;
- the cards in the power-button menu (Quick Access Wallet);
- the Wear OS companion and its Bluetooth sync;
- letting Gadgetbridge read the cards, and the crash report prompt (ACRA);
- the wallpaper-derived Material You colours: the port uses Catima's fixed palette;
- adding a card from a barcode in a PDF file: the SDK has no public PDF page renderer.

Known rough edges:

- the "Pure black background" setting for OLED screens is not there;
- photos are not cropped: the original's cropper is missing, and a picked photo is only scaled down;
- after an export there is no "Send" button; the file is saved through the system file picker instead;
- the thumbnail colour taken from a card's icon approximates Android's Palette, so it can differ slightly from the original's;
- the camera permission is asked from an "Allow camera access" button on the scan screen, not as soon as the scanner opens;
- the screens were checked against the original's by hand, on one phone; no automated visual comparison was run.

## Build and install

You need the OpenHarmony SDK (API 23), the OpenHarmony command-line tools, and the [`oniro-app`](https://www.npmjs.com/package/@oniroproject/oniro-app) CLI.

```sh
oniro-app build          # builds a signed HAP under entry/build/default/outputs/default/
oniro-app app install    # installs it on the connected device or emulator
oniro-app app launch
```

The repository carries no signing material. Before the first build, run `oniro-app sign --bootstrap` to generate development keys; it fills `signingConfigs` in `build-profile.json5` and writes the keys to `signatures/` (git-ignored). Keep that local change to `build-profile.json5` out of commits.

The unit tests are under `entry/src/ohosTest`.

## Releasing

Releases go to the [Oniro App Store](https://store.iparo.app) from GitHub Actions ([`.github/workflows/oniro-store.yml`](.github/workflows/oniro-store.yml)). The shared [`oniro-app-store-actions`](https://github.com/eclipse-oniro4openharmony/oniro-app-store-actions) workflow builds the HAP from the tagged commit, attaches it to a GitHub release and registers it with the store, which marks it *Built from source*. No secrets are stored in the repository.

1. Raise `versionCode` (and `versionName`) in `AppScope/app.json5`; the store accepts only a higher `versionCode` than the last published one.
2. Commit and push to `main`.
3. Tag and push: `git tag v2.46.2 && git push origin v2.46.2`.

CI signs with the SDK's development key. The first release creates the store listing, owned by the GitHub account that pushed the tag, which must have signed in to the store once.

## How it was made

The port was produced by an automated app factory, in one of its port-loop runs: it reads the Android source and records the app on an emulator, writes a specification (`.factory/appspec.json`), has coding agents implement it, and checks the result on a device against the original's recorded behaviour and screenshots. The commit history is a single commit, the result of that run. No code was written by hand.

## Licence and credits

Catima is by Sylvia van Os and the [CatimaLoyalty](https://github.com/CatimaLoyalty) contributors, based on Branden Archer's Loyalty Card Keychain, and licensed under the GNU General Public License v3.0. This port is a derivative work under the same licence; see [LICENSE](LICENSE). The launcher icon is the original's.
