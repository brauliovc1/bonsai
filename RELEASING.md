# Releasing Bonsai

A release is a tag. Pushing `v1.2.3` makes GitHub Actions test the code, build `Bonsai-1.2.3.dmg` and
`bonsai-1.2.3-macos.zip`, sign both with the Developer ID certificate, have Apple notarize them, and publish them
as a GitHub release with a `SHA256SUMS` file. People then download Bonsai and open it like any other app, with no
trip to System Settings.

Signing puts your Developer ID on the app; notarizing sends each build to Apple, which scans it and issues a ticket
that macOS checks. `make dist` does both when it is given a certificate and a notarytool profile, and the release
workflow refuses to publish a tag without them.

## Once: the certificate and the notary profile

These use your Apple Developer account, so only you can do them.

1. **The certificate.** In Xcode, open Settings › Accounts, select your team, click **Manage Certificates…**, then
   **+** › **Developer ID Application**. Xcode keeps the private key in your login keychain. Only the account holder
   can make one, and only once Apple has approved the membership.
2. **A password for the notary service.** At [account.apple.com](https://account.apple.com), open Sign-In and
   Security › App-Specific Passwords and make one, for example "Bonsai notarization".
3. **The notarytool profile.** Save that password in your keychain as a profile named `bonsai`. notarytool asks for
   the password; your Team ID is under Membership details at
   [developer.apple.com/account](https://developer.apple.com/account).

   ```bash
   xcrun notarytool store-credentials bonsai --apple-id "you@example.com" --team-id "TEAMID"
   ```

## A signed build on your Mac

```bash
make dist VERSION=1.2.3 SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" NOTARY_PROFILE=bonsai
```

This builds both slices and signs the app and the CLI with the hardened runtime and a secure timestamp. It notarizes
the app and staples its ticket, builds the dmg from it, signs the dmg, notarizes and staples that too, and notarizes
the CLI zip. Each notarization usually takes a few minutes; `spctl` checks the app and the dmg as Gatekeeper will. The
first time, macOS may ask whether `codesign` can use the certificate's key: choose **Always Allow**.

`security find-identity -v -p codesigning` lists the identities on your Mac, with the exact name to pass.

## Once: the signing secrets on GitHub

The release workflow signs and notarizes when these repository secrets exist (Settings › Secrets and variables ›
Actions), and a pushed tag stops before building anything when they don't:

| Secret | What it holds |
|---|---|
| `MACOS_CERTIFICATE` | The Developer ID Application certificate and its private key, exported as a .p12, in base64 |
| `MACOS_CERTIFICATE_PASSWORD` | The password given to the .p12 when it was exported |
| `APPLE_ID` | Your Apple ID |
| `APPLE_TEAM_ID` | Your Team ID |
| `APPLE_APP_PASSWORD` | The app-specific password from step 2 |

To make the .p12, open Keychain Access, select **My Certificates** in the login keychain, right-click
"Developer ID Application: …" and choose **Export**. Then set the secrets with the GitHub CLI, which reads each value
from a file or asks for it, so none of them lands in your shell history:

```bash
base64 -i Bonsai.p12 | gh secret set MACOS_CERTIFICATE
gh secret set MACOS_CERTIFICATE_PASSWORD
gh secret set APPLE_ID
gh secret set APPLE_TEAM_ID
gh secret set APPLE_APP_PASSWORD
```

Delete the .p12 file afterwards. A manual run (Actions › Release › Run workflow) builds the same files, signed and
notarized, and attaches them to the run without publishing anything: a good first test.

## Each release

1. Merge what you want to ship into `main` and wait for CI to pass.
2. Tag the commit and push the tag:

   ```bash
   git tag v1.2.3
   git push origin v1.2.3
   ```

3. Watch Actions › Release. When it finishes, the release is on GitHub with the dmg, the zip and `SHA256SUMS`.
4. Homebrew: in the `brauliovc1/homebrew-tap` repository, set `version` and `sha256` in `Casks/bonsai.rb` to the new
   version and the dmg's line in `SHA256SUMS`. `packaging/homebrew/bonsai.rb` is the cask to start that repository
   from.
