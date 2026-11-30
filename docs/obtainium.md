# Obtainium: follow our own Android builds on a phone

[Obtainium](https://github.com/ImranR98/Obtainium) installs an app from a Forgejo repo's releases and offers each newer release as an update, with no adb after the first install. On our phones it follows the Markor fork and, once the private `android-builds` repo exists, the barrage and playground APKs.

## Status of android-builds

The private repo `kblack0610/android-builds` does not exist yet (checked 2026-11-30). nc-133 creates it and makes `scripts/release/publish.sh` in unity-core-playground attach each phone APK to a release there; that row is now nc-135 on the notes-cockpit sheet. Everything below marked "planned" comes from the nc-87 design. When nc-135 lands, correct the planned values here in the same PR.

## 1. Install Obtainium

The productivity app set installs the F-Droid build of Obtainium (`dev.imranr.obtainium.fdroid`), along with the rest of that set (its `base.txt` include and AnkiDroid):

```bash
./provision.sh apps --set productivity --preview   # what it would install
./provision.sh apps --set productivity
```

## 2. Make a read-only Forgejo token

`android-builds` is private, so Obtainium needs a token to see its releases. The Markor fork is public and needs none.

1. Sign in at `https://git.kennethblack.me`, open Settings, Applications (`/user/settings/applications`) and generate a token named `obtainium`.
2. Give it `repository: Read` and nothing else. Read access covers every repo the account can see, private ones included, so never grant more than read.
3. Copy it once and store it in rbw as `forgejo_obtainium_read` (planned: this doc names the item and it does not exist yet). Every phone uses the same token. If a phone is lost, delete the token in Forgejo, make a new one, and enter it again on the other phones.

## 3. Add each app

In Obtainium, tap Add app and fill in:

- App source URL: `https://git.kennethblack.me/kblack0610/android-builds`. Use this public host: the LAN-only Forgejo host fails away from home.
- Override source: `Forgejo (Codeberg)`.
- ForgeJo access token: the token from step 2. For a self-hosted Forgejo, Obtainium keeps the token per app; the global token under Settings applies only to codeberg.org (Obtainium's `lib/app_sources/codeberg.dart`, checked 2026-11-30). Enter it for each app.
- Filter release titles by regex: the app's filter from the table below. Both apps publish to the same repo, so without a filter an entry follows whichever release is newest.
- Leave the APK link filter at its default (`.apk$`): each release carries one APK.

| App | Package | Release title filter (planned) |
|---|---|---|
| barrage | `com.blacknbrown.barrage` | `^barrage-v` |
| playground | `com.blacknbrown.playground` | `^unity-core-playground-v` |

The filter matches the release title, which nc-133 plans to set to the tag. The planned tag is `<package>-v<version>`, with `<package>` being the Forgejo package `publish.sh` uploads to (`barrage`, from `scripts/build/games/shapecity.json`, and `unity-core-playground`). Then tap Add. Obtainium lists the newest matching release, and Install fetches its APK.

The Markor fork (`net.gsantner.markor.kb`) is added the same way, from `https://git.kennethblack.me/kblack0610/markor`, with no token and no filter.

## Updates and a new phone

Obtainium checks each app in the background and shows an update when a newer release matches the filter. Every build of an app is signed with that app's one release key (nc-133 keeps it that way), so an update installs over the old app and keeps its data.

On a new phone, repeat steps 1 and 3 with the token from rbw.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Add app finds no releases, or says 404 | The token is missing or lacks `repository: Read`, or `android-builds` does not exist yet (nc-135) | Edit the app and paste the token again; check the repo exists at `https://git.kennethblack.me/kblack0610/android-builds` while signed in |
| Works at home, fails on mobile data | The source URL uses the LAN-only Forgejo host | Remove the app and add it again with `git.kennethblack.me` |
| Update fails with a signature or package conflict | The installed copy came from another key: the Play Store, a debug build, or an adb install of a local build | Uninstall the app (its data goes with it), then install it from Obtainium |
| An entry offers the other app's APK | The release title filter is empty or wrong | Edit the app and set the filter from the table |
| No release matches the filter, though the repo has releases | The titles nc-135 publishes differ from the planned `<package>-v<version>` | Read a release title in the repo and fix the filter here and on the phone |
| The add form has no ForgeJo access token field | An older Obtainium, which read the token from its global GitHub token setting | Update Obtainium (it can track itself, or update it from F-Droid), then add the app again |
