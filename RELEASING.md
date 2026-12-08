# Releasing Bonsai

A release is a GitHub release for a tag like `v1.2.3`, with `Bonsai-1.2.3.dmg`, `bonsai-1.2.3-macos.zip` and a
`SHA256SUMS` file. Both files are signed with the Developer ID certificate and notarized by Apple, so people download
Bonsai and open it like any other app, with no trip to System Settings. Homebrew installs the same dmg.

Signing puts your Developer ID on the app; notarizing sends each build to Apple, which scans it and issues a ticket
that macOS checks. `make dist` does both when it is given a certificate and a notarytool profile. A release is built
either on your Mac, which is how 0.1.0 was made, or by GitHub Actions when you push the tag, once the signing secrets
are on GitHub. Pick one way for each release: the release workflow refuses to publish a tag without the secrets.

## Once: the certificate and the notary profile

These use your Apple Developer account, so only you can do them.

1. **The certificate.** In Xcode, open Settings › Accounts, select your team, click **Manage Certificates…**, then
   **+** › **Developer ID Application**. Xcode keeps the private key in your login keychain. Only the account holder
   can make one, and only once Apple has approved the membership.

   If Xcode says only the Account Holder can do that, make it on the website. In Keychain Access, choose Keychain
   Access › Certificate Assistant › **Request a Certificate From a Certificate Authority…**, enter your email, choose
   **Saved to disk** and save the request. At
   [developer.apple.com › Certificates](https://developer.apple.com/account/resources/certificates/list), click **+**,
   choose **Developer ID Application**, upload the request, then download the certificate and double-click it.
2. **A backup of the key.** The certificate's private key exists only in your keychain. In Keychain Access, select
   **My Certificates** in the login keychain, right-click "Developer ID Application: …", choose **Export**, and keep
   the .p12 file and its password somewhere safe. Without it, no other Mac can sign Bonsai with this certificate.
3. **A password for the notary service.** At [account.apple.com](https://account.apple.com), open Sign-In and
   Security › App-Specific Passwords and make one, for example "Bonsai notarization".
4. **The notarytool profile.** Save that password in your keychain as a profile named `bonsai`. notarytool asks for
   the password; your Team ID is under Membership details at
   [developer.apple.com/account](https://developer.apple.com/account).

   ```bash
   xcrun notarytool store-credentials bonsai --apple-id "you@example.com" --team-id "TEAMID"
   ```

## A release built on your Mac

1. **Build it** in a clean checkout of the commit you want to ship, once it is merged into `main` and CI has passed.
   A worktree of `main` keeps your own checkout out of the way:

   ```bash
   git worktree add --detach ../bonsai-release main
   cd ../bonsai-release
   make dist VERSION=1.2.3 SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" NOTARY_PROFILE=bonsai
   ```

   This builds both slices and signs the app and the CLI with the hardened runtime and a secure timestamp. It
   notarizes the app and staples its ticket, builds the dmg from it, signs the dmg, notarizes and staples that too,
   and notarizes the CLI zip; `spctl` checks the app and the dmg as Gatekeeper will. The files land in `dist/`.
   `security find-identity -v -p codesigning` lists the identities on your Mac, with the exact name to pass. The
   first time, macOS may ask whether `codesign` can use the certificate's key: choose **Always Allow**.

   Apple usually answers each notarization within minutes, but a new account's first one can take hours. Keep the
   Mac awake and online until the build ends: if the connection drops, the build stops while Apple keeps checking.
   `xcrun notarytool history --keychain-profile bonsai` lists Apple's answers; once Apple has accepted a build,
   running `make dist` again gets through in minutes.
2. **Publish it** from the same folder. Pushing the tag starts the release workflow, which stops with an error when
   the signing secrets aren't on GitHub, so pause it while the tag goes up. Write the release notes in a file first;
   the 0.1.0 release is an example.

   ```bash
   gh workflow disable release.yml
   git tag -a v1.2.3 -m "Bonsai 1.2.3"
   git push origin v1.2.3
   gh release create v1.2.3 dist/* --title "Bonsai 1.2.3" --notes-file notes.md --verify-tag
   gh workflow enable release.yml
   ```

3. **Update Homebrew**, as below. Then `git worktree remove ../bonsai-release` from your own checkout.

## A release built by GitHub

### Once: the signing secrets

The release workflow signs and notarizes when these repository secrets exist (Settings › Secrets and variables ›
Actions), and a pushed tag stops before building anything when they don't:

| Secret | What it holds |
|---|---|
| `MACOS_CERTIFICATE` | The Developer ID Application certificate and its private key, exported as a .p12, in base64 |
| `MACOS_CERTIFICATE_PASSWORD` | The password given to the .p12 when it was exported |
| `APPLE_ID` | Your Apple ID |
| `APPLE_TEAM_ID` | Your Team ID |
| `APPLE_APP_PASSWORD` | The app-specific password from step 3 |

The .p12 is the backup from step 2. Set the secrets with the GitHub CLI, which reads each value from a file or asks
for it, so none of them lands in your shell history:

```bash
base64 -i Bonsai.p12 | gh secret set MACOS_CERTIFICATE
gh secret set MACOS_CERTIFICATE_PASSWORD
gh secret set APPLE_ID
gh secret set APPLE_TEAM_ID
gh secret set APPLE_APP_PASSWORD
```

A manual run (Actions › Release › Run workflow) builds the same files, signed and notarized, and attaches them to the
run without publishing anything: a good first test.

### Each release

1. Merge what you want to ship into `main` and wait for CI to pass.
2. Tag the commit and push the tag:

   ```bash
   git tag -a v1.2.3 -m "Bonsai 1.2.3"
   git push origin v1.2.3
   ```

3. Watch Actions › Release. When it finishes, the release is on GitHub with the dmg, the zip and `SHA256SUMS`.
4. **Update Homebrew**, as below.

## Homebrew

`brew install --cask brauliovc1/tap/bonsai` reads `Casks/bonsai.rb` in the
[brauliovc1/homebrew-tap](https://github.com/brauliovc1/homebrew-tap) repository. After each release, set its
`version` to the new version and its `sha256` to the dmg's line in `SHA256SUMS`, check it, and push:

```bash
brew tap brauliovc1/tap            # once: Homebrew's clone of the tap
brew trust brauliovc1/tap          # once: Homebrew loads casks only from taps you trust
cd "$(brew --repository brauliovc1/tap)" && git pull
# set version and sha256 in Casks/bonsai.rb
brew style --cask brauliovc1/tap/bonsai
brew audit --cask --online --strict brauliovc1/tap/bonsai
git commit -am "Bonsai 1.2.3" && git push
```

`brew audit --online` downloads the dmg from the release and checks it against the `sha256`. People who install by
the full name, as the README does, trust the cask in the same step. `packaging/homebrew/bonsai.rb` is a copy of the
cask for reference.
