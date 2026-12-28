# Apple account: what is registered, how builds are signed, how the schema reaches Production

Set up in SHOPPING-574 for sync, sharing and the Watch app. No secrets are in this file.

## What is registered

| Thing | Identifier | How |
| --- | --- | --- |
| App ID | `com.mggarofalo.milkandbananas` (`8XBAU2CU95`) | API, SHOPPING-564 |
| Watch App ID | `com.mggarofalo.milkandbananas.watchkitapp` (`3778DZL9B6`) | API |
| iCloud container | `iCloud.com.mggarofalo.milkandbananas` | by hand in the developer portal |
| iCloud (CloudKit) on both App IDs, with that container | `ICLOUD`, `ICLOUD_VERSION` = `XCODE_6` | capability by API, container by hand |
| Push Notifications on both App IDs | `PUSH_NOTIFICATIONS` | API |
| iCloud Extended Share Access on both App IDs | `ICLOUD_EXTENDED_SHARE_ACCESS` | by hand |

The App Store Connect API (`python3 ~/Source/plumb/scripts/asc.py METHOD PATH [JSON]`) cannot create a container, cannot attach one to an App ID, and refuses to add `ICLOUD_EXTENDED_SHARE_ACCESS` (409, "not a valid value"), although it lists that capability when reading. Those three are done at developer.apple.com → Certificates, Identifiers & Profiles → Identifiers.

Treat the container and both App IDs as permanent: the portal offers no way to delete a container (not rechecked here), and an App ID that has been uploaded in a build cannot be deleted.

## Profiles

Both are `IOS_APP_STORE` profiles for the one Apple Distribution certificate in the build-signing keychain (`H9TT2TW6B6`), expire on 2027-12-06 with it, and are kept in `~/.config/milkandbananas/` (mode 600).

| File | Profile name | For |
| --- | --- | --- |
| `appstore.mobileprovision` | `milkandbananas App Store Sync` (`SM2B63QKXF`) | the app |
| `appstore-watch.mobileprovision` | `milkandbananas Watch App Store` (`27A57987X3`) | the Watch app |

Both profiles name the container, set `aps-environment` to `production`, and allow three share-access values (`InProcessShareAccessRequests`, `InProcessShareOwnerParticipantInfo`, `InProcessOneTimeLinks`); the app is to claim only the last. A profile is a list of what an app may claim, so it also signs today's app, which claims none of them. That is why it sits at the path the first profile had and `archive.sh` needed no switch for the app.

**Changing an App ID's capabilities or containers makes every existing profile for it `INVALID`.** It happened to the first profile (`milkandbananas App Store Local`, kept as `appstore-564-invalid.mobileprovision`) the moment iCloud and push were enabled. After any such change, create a new profile and save it over the file. The same goes when the Distribution certificate is replaced.

To see what a profile allows:

```bash
openssl smime -inform der -verify -noverify -in ~/.config/milkandbananas/appstore.mobileprovision 2>/dev/null |
    plutil -extract Entitlements xml1 -o - -
```

## The Watch app and `scripts/archive.sh`

The Watch app is embedded in the iPhone app, and the script exports both in one `.ipa`. It installs both profiles, passes their names as the build settings `APP_PROVISIONING_PROFILE` and `WATCH_PROVISIONING_PROFILE`, and lists both bundle IDs in the export options. Each app target's Release `PROVISIONING_PROFILE_SPECIFIER` is its own setting. A profile passed on the command line under the plain setting name reaches every target and fails the archive.

Each target has an entitlements file in `Config/`, named by `CODE_SIGN_ENTITLEMENTS`:

| Key | `App.entitlements` | `Watch.entitlements` |
| --- | --- | --- |
| `com.apple.developer.icloud-container-identifiers` | `iCloud.com.mggarofalo.milkandbananas` | the same |
| `com.apple.developer.icloud-services` | `CloudKit` | `CloudKit` |
| `aps-environment` | `development` (the App Store export signs it as `production`) | the same |
| `com.apple.developer.icloud-extended-share-access` | `InProcessOneTimeLinks` | absent: the Watch never invites |

To check an export, unzip the `.ipa` and read both:

```bash
codesign -d --entitlements - Payload/MilkAndBananas.app
codesign -d --entitlements - Payload/MilkAndBananas.app/Watch/MilkAndBananasWatch.app
```


Verified in SHOPPING-579 on an export of 1.0 (202612280353), which was then deleted and never uploaded: both apps are signed by the Apple Distribution certificate; both carry the container, `CloudKit`, `aps-environment` `production` and `icloud-container-environment` `Production`; only the iPhone app carries `InProcessOneTimeLinks`; the Watch app has the iPhone app's version and build number. Not verified: that App Store Connect accepts the upload, and that TestFlight installs the Watch app.

## From schema to CloudKit Production, without a cabled device

TestFlight builds use the Production environment. Production has only the record types and fields that were deployed to it; an app cannot add them by saving a record, as it can in Development. So the schema must be in Production before a TestFlight build can sync.

Production accepts additions only. Apple: "you can't delete record types or fields that are already in production." A wrong name or type stays forever.

The path, with who does each step:

1. **Write the schema as a text file in the repository** (a `.ckdb` file in CloudKit's schema language), from the fields in `docs/design.md`. The sync issue does this.
2. **Management token (the user, once a year).** Sign in at `https://icloud.developer.apple.com/dashboard/account/tokens`, create a Management Token, and save it in a terminal on this Mac:

   ```bash
   xcrun cktool save-token --type management --method file
   ```

   With no token argument the tool asks for it with a hidden prompt, so it is never on screen or in shell history. `--method file` puts it under `~/.config/cktool`; the default is the login keychain, which an agent shell on this Mac may not be able to read. Apple says the token lasts one year by default and can be revoked in the Console's settings. Nobody pastes it into a chat, a script or the repository.
3. **Validate and import into Development (an agent).** Export first, to see whether the container already has a `Users` type that the file must carry:

   ```bash
   xcrun cktool export-schema   --team-id 649367BDD4 --container-id iCloud.com.mggarofalo.milkandbananas --environment development
   xcrun cktool validate-schema --team-id 649367BDD4 --container-id iCloud.com.mggarofalo.milkandbananas --environment development --file cloudkit/schema.ckdb
   xcrun cktool import-schema   --team-id 649367BDD4 --container-id iCloud.com.mggarofalo.milkandbananas --environment development --validate --file cloudkit/schema.ckdb
   ```

   Development can be reset (`cktool reset-schema`), so mistakes here cost nothing.
4. **Run the app once against Development (the owner signs a simulator in to iCloud; an agent does the rest).** The app creates the Home and makes one invitation, so the share's own record type exists before the deploy. The steps are in [sync-schema.md](sync-schema.md), "The run against Development".
5. **Export Development and compare it with the file (an agent).** This is the only check that what the app writes matches the file.
6. **Deploy to Production (the owner, in the browser).** CloudKit Console → the container → **Deploy Schema Changes** → review the list → **Deploy**. Apple's pages name the Console as the thing that promotes a schema; this is the step that cannot be undone, so it stays a person's click after reading the list.
7. **Check (an agent).** `xcrun cktool export-schema … --environment production` and compare with the export of step 5.

Checked in the tool (cktool 1.0.23001) and Apple's pages (`developer.apple.com/icloud/ck-tool/`, `/icloud/cloudkit/automating/`, "Deploying an iCloud container's schema", "Integrating a text-based schema into your workflow"):

- The token is read from `--token`, the `CLOUDKIT_MANAGEMENT_TOKEN` environment variable, or what `save-token` stored. Use only the last.
- Apple describes `import-schema` as applying a schema "against the development database", and says the command line tools install to the sandbox "while the CloudKit dashboard promotes a schema to the production environment."

Not verified, because no token exists yet and nothing was to be deployed in SHOPPING-574:

- Whether the server refuses `import-schema --environment production`. The tool's option parser accepts the word `production` for `--environment`; Apple's pages only show `development`. Do not try it: if it worked it would skip the review in step 4.
- Whether a container that no app has ever opened already has a Development environment that `import-schema` can write to. The first import in step 3 will show it.
- Whether a token saved with `--method file` or in the keychain can be read from a Rex agent shell.
- Whether Production allows changing a field's type or indexes later. Assume it does not.
