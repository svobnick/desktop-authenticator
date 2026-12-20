# Desktop Authenticator

Two-factor codes in the Mac menu bar. Press **⌥⌘A**, type a few letters of the service, press
**Return**: the code is in the clipboard and the focus is back in the app you came from, ready for
⌘V.

## Install

Needs macOS 14 or later and Xcode (or its command line tools).

```sh
scripts/build-app.sh --install   # builds, copies to ~/Applications and starts it
```

With an Apple Development certificate on the Mac the build is signed with it; with several, name
one in `SIGN_IDENTITY` or in a `.signing-identity` file in the repo root.

Then open the shield in the menu bar → ⋯ → Settings… and turn on **Launch at login**.

## Use

| Keys | What happens |
| --- | --- |
| ⌥⌘A | Open or close the list (change it in Settings) |
| type | Filter by service or account name |
| ↑ ↓ | Move the highlight |
| Return | Copy the highlighted code and go back |
| ⌘1 … ⌘9 | Copy the code of that row |
| Esc | Close |

Right-click a row to rename or delete it. Right-click the menu bar shield for the menu.
A copied code leaves the clipboard after 30 seconds unless something else was copied since
(switch off in Settings), and clipboard managers are asked not to keep it.

## Add accounts

Open **Add Account…** (the **+** in the list):

- **From Google Authenticator:** on the phone open ⋮ → Transfer accounts → Export accounts, then
  **Scan with Camera** and hold the phone's QR code up to the Mac. A long list is split into
  several codes: show them one after another. Google's cloud sync has no public API, so there is
  no way to sign in to Google and pull the keys directly; the export QR code carries the same keys.
- **From a site's setup QR code:** take a screenshot of it to the clipboard (⌃⇧⌘4) and press
  **From Clipboard**, or save it and use **Open Image…**.
- **By hand:** paste an `otpauth://` link, or the setup key with the service and account names.

Only TOTP accounts are supported; HOTP accounts in an export are skipped and counted.

## Backup

Settings → Encrypted backup: pick a folder (the Google Drive folder of Drive for desktop is
suggested when there is one), set a backup password, and turn it on. From then on every change
rewrites `Desktop Authenticator.dabackup` there, encrypted with the password (PBKDF2-SHA256 with
600,000 rounds, AES-256-GCM), and Drive carries it to the cloud. Without the password the file
cannot be opened, so keep the password somewhere safe.

To restore on another Mac: Add Account → Restore Backup…, pick the file, type the password.
Turning backup on over a folder that already has a backup merges its accounts in first, so an
existing backup is never written over by an empty list.

## Move accounts to a phone

⋯ → Export to Google Authenticator… asks for Touch ID and shows the accounts as transfer QR codes.
On the phone: Google Authenticator → ⋮ → Transfer accounts → Import accounts → Scan QR code.
Accounts whose codes change every 60 seconds, or that have 7 digits, cannot be held by Google
Authenticator and are listed as left out. The window is hidden from screenshots and screen sharing.

## Where the secrets are

The first ⌥⌘A after the Mac locks, sleeps or switches users asks for Touch ID (or the login
password); until the next lock the list opens without asking. The codes are not kept in memory
while the Mac is locked. Turn it off in Settings if the Mac never leaves your sight.

They are in the login Keychain, as one item named "Desktop Authenticator accounts". Nothing goes over the
network. The first time, the Keychain asks whether the app may read the item: answer **Always
Allow**. Builds signed with the same Apple Development certificate are not asked again.

## Develop

```sh
swift test                                   # tests of the core
scripts/build-app.sh                         # build/Desktop Authenticator.app
open "build/Desktop Authenticator.app" --args --demo --show   # made-up accounts, Keychain untouched
```

`--show` opens the list at launch and `--add` the add-account window. The working rules are in
`CLAUDE.md`.
