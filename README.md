# Desktop Authenticator

Two-factor codes in the Mac menu bar. Press **⌥⌘A**, type a few letters of the service, press
**Return**: the code is in the clipboard and the focus is back in the app you came from, ready for
⌘V. No window to find, no phone to unlock.

<!-- demo: docs/demo.gif goes here once recorded -->

- **Fast.** A global shortcut opens the list with the cursor in search; Return or ⌘1…⌘9 copies a
  code and hands the focus back.
- **Brings your phone's accounts over in one scan.** Reads Google Authenticator's "Transfer
  accounts" QR codes from the Mac's camera, the clipboard or an image file, and writes them back
  for the phone.
- **Locked when the Mac is.** Touch ID the first time after the screen locks; the codes are not in
  memory while it is locked.
- **Backed up, encrypted.** An encrypted copy is saved to a folder of your choice, such as Google
  Drive, after every change.
- **Local only.** No account, no server, no network. Secrets live in the macOS Keychain.

TOTP only (the codes of almost every site); HOTP accounts are skipped on import.

## Install

Desktop Authenticator is built from source. It needs macOS 14 or later and Xcode or its command
line tools.

```sh
git clone https://github.com/svobnick/desktop-authenticator.git
cd desktop-authenticator
scripts/build-app.sh --install   # builds, copies to ~/Applications and starts it
```

The shield appears in the menu bar and the app turns on launch at login the first time it runs
(Settings can turn it off).

**Signing.** With an Apple Development certificate on the Mac the build is signed with it, so the
Keychain remembers "Always Allow" across rebuilds. With several, name one in `SIGN_IDENTITY` or in
a `.signing-identity` file in the repo root. Without any, the build is signed ad hoc and the
Keychain asks again after each rebuild.

## Use

| Keys | What happens |
| --- | --- |
| ⌥⌘A | Open or close the list (change it in Settings) |
| type | Filter by service or account name |
| ↑ ↓ | Move the highlight |
| Return | Copy the highlighted code and go back |
| hold ⌘ | Show each row's number |
| ⌘1 … ⌘9 | Copy the code of that row |
| Esc | Close |

Right-click a row to rename or delete it, or the menu bar shield for the menu. A copied code
leaves the clipboard after 30 seconds unless something else was copied since, and clipboard
managers are asked not to keep it.

## Add accounts

Open **Add Account…** (the **+** in the list):

- **From Google Authenticator:** on the phone open ⋮ → Transfer accounts → Export accounts, then
  **Scan with Camera** and hold the phone's QR code up to the Mac. A long list is split into
  several codes: show them one after another. Google's cloud sync has no public API, so signing
  in to Google to pull the keys is not possible; the export QR code carries the same keys.
- **From a site's setup QR code:** screenshot it to the clipboard (⌃⇧⌘4) and press **From
  Clipboard**, or save it and use **Open Image…**.
- **By hand:** paste an `otpauth://` link, or the setup key with the service and account names.
- **From a backup:** **Restore Backup…**, pick the file, type its password.

## Move accounts to a phone

⋯ → **Export to Google Authenticator…** asks for Touch ID and shows the accounts as transfer QR
codes. On the phone: Google Authenticator → ⋮ → Transfer accounts → Import accounts → Scan QR
code. Accounts Google Authenticator cannot hold (a 60-second period, 7 digits) are listed as left
out. The window is hidden from screenshots and screen sharing.

## Backup

Backup is off until you set it up. Settings → Backup → **Set Up…**: choose a folder (one inside
Google Drive, iCloud Drive or Dropbox keeps the copy in the cloud), set a backup password, turn it
on. Every change then rewrites `Desktop Authenticator.dabackup` there, and your sync client
carries it to the cloud. Without the password
the file cannot be opened, so keep the password somewhere safe.

Turning backup on over a folder that already has a backup merges its accounts in first, and an
empty list never overwrites a backup.

## Security model

- **Storage.** All accounts are one generic-password item in the login Keychain; the backup
  password is a second one. Nothing is written anywhere else, except the backup file you turn on.
- **Unlock.** The accounts are read from the Keychain on first use and dropped from memory when the
  screen locks, the Mac sleeps or the user switches. The next opening asks for Touch ID or the
  login password through LocalAuthentication (Settings can turn this off). Export always asks.
- **Backup file.** JSON with the key-derivation parameters and the sealed accounts: PBKDF2-SHA256
  with 600,000 rounds and a random 16-byte salt, then AES-256-GCM, which also detects any change to
  the file. See `Sources/AuthenticatorCore/Backup.swift`.
- **Network.** None. The app makes no network requests; cloud copies are made by your own sync
  client from the folder you choose.
- **Not covered.** Anyone using your Mac while it is unlocked and after Touch ID can read the
  codes, as with any authenticator on an unlocked phone.

## Develop

```sh
swift test                                   # tests of the core
scripts/build-app.sh                         # build/Desktop Authenticator.app
open "build/Desktop Authenticator.app" --args --demo --show   # made-up accounts, Keychain untouched
```

`--demo` shows made-up accounts and never touches the Keychain, `--show` opens the list at launch
and `--add` the add-account window. The code layout and working rules are in `CLAUDE.md`.
Pull requests are welcome.

## License

MIT, see `LICENSE`.
