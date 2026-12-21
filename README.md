# APDIO Calendar

Operational Research events for the Portuguese community, with no central database.
Events are YAML files in this repository. Every change is reviewed, then a pipeline
publishes read-only feeds that the Android and iOS app downloads. Favourites and
reminders stay on each user's phone.

The design and its trade-offs are in [docs/](docs/): the requirements, the
centralised architecture it was compared against, and the analysis that recommends
this model (M1 + M3).

## How an event gets published

1. An organiser or moderator proposes a file `events/<year>/<id>.yaml` in a pull request.
2. The `Validate` workflow checks it against the schema and the safety rules.
3. A moderator reviews and approves. Nothing reaches the public without this step.
4. On merge, the `Publish` workflow builds the feeds, signs them and deploys them.

## Repository layout

| Path | Content |
| --- | --- |
| `events/` | One YAML file per event, in a folder named after the year it starts |
| `schema/event.schema.json` | Fields an event may have |
| `schema/taxonomies.yaml` | Allowed event types, topics, audiences, regions and deadline kinds, with PT and EN labels |
| `tools/build.py` | Validates the events and builds the feeds |
| `tools/keygen.py` | Creates the signing key pair |
| `tests/` | Tests of the pipeline |
| `app/` | Flutter app for Android and iOS |
| `docs/` | Requirements and architecture documents |

## Event file

Only `pt` text is required; add `en` when available. Use dates (`2027-03-21`) for
all-day events or local date and time (`2026-11-06T09:30`) for both `start` and `end`.
See [events/2027/io2027.yaml](events/2027/io2027.yaml) for an example.

Text fields accept plain text or Markdown. HTML, control characters and links that
are not `https://` are rejected. The file name must equal the `id`.

### Event image

An event can carry one picture, shown in the agenda, on the event page and on the
shared web page. Put the file next to the event file, with the same name as the
`id`, and refer to it:

```yaml
image: io2027.png
image_alt:
  pt: "Logótipo do congresso IO2027"
  en: "IO2027 congress logo"
image_credit: "© APDIO / IO2027"
```

- JPEG or PNG, at most 2 MB, at least 400 × 150 pixels. `image_alt` is required
  with an image; `image_credit` is optional.
- The build never publishes the file as it was sent. It decodes the picture,
  re-encodes it as JPEG (which removes EXIF data such as GPS position) and writes
  a large version (longest side 1280) and a thumbnail (longest side 256). The
  app shows the whole picture, never a crop.
- Whoever proposes the event must have the right to publish the picture. The
  pull request template asks the proposer to confirm this.

## Published feeds

| File | Use |
| --- | --- |
| `events.json` | All events and taxonomies, for the app |
| `calendar.pt.ics`, `calendar.en.ics` | Calendars people can subscribe to in Google, Outlook or Apple Calendar |
| `e/<id>/index.html` | Page shown when a shared event link is opened without the app |
| `e/<id>/event.pt.ics`, `event.en.ics` | One event, to download |
| `img/<id>.<size>.<hash>.jpg` | Event pictures; the SHA-256 of each is inside `events.json` |
| `manifest.json` | SHA-256 and size of every file above |
| `manifest.json.sig` | Ed25519 signature of `manifest.json` |

The app holds the public key. It accepts `events.json` only when the signature of
the manifest is valid and the hash in the manifest matches, so a compromised host
cannot inject events. Each picture is checked against the hash in `events.json`
before it is shown; a picture that does not match is discarded.

## Run locally

```sh
pip install -r requirements.txt
python -m unittest discover -s tests
python tools/build.py --check        # validate the events
python tools/build.py --out dist     # build the feeds (unsigned without the key)
```

## The app

One Flutter codebase in [app/](app/) for Android and iOS. It has no accounts and
talks to no server other than the static feed.

- **Feed**: downloads `manifest.json`, its signature and `events.json` over HTTPS,
  checks the Ed25519 signature and the SHA-256, and refuses a feed older than the
  one it already has. The last verified feed is kept on the device for offline use.
- **User data**: favourites and the language choice are stored only on the phone,
  encrypted with the iOS Keychain or the Android Keystore. "Delete my data" in
  Settings removes them.
- **Reminders**: local notifications scheduled by the phone itself, 1 hour, 1 day or
  1 week before saved events and their deadlines. Permission is asked when the user
  first saves an event. No push server.
- **Content**: text from the feed is shown as plain text. Links must be `https` and
  open in the system browser, never inside the app.
- **Screens**: agenda with search and filters, month view, favourites, event detail
  (add to calendar, maps, share, register), settings. Portuguese and English.

```sh
cd app
flutter test
flutter run --dart-define=FEED_URL=https://<feed host>/ --dart-define=FEED_PUBLIC_KEY=<public key>
```

`FEED_PUBLIC_KEY` is the public key printed by `tools/keygen.py`. A build without
both values shows a configuration message and loads nothing.

The files in `app/test/fixtures/` are a feed built by `tools/build.py` and signed
with a throwaway key; they prove the app accepts what the pipeline produces.
Rebuild them when the feed format changes.

On Linux, if the Android emulator closes when the app starts, run it with
`-gpu swiftshader_indirect` (software graphics).

iOS builds need macOS with Xcode (a Mac, Codemagic, or a GitHub macOS runner).
Android builds need the Android SDK and a JDK.

## Android release build

```
cd app
flutter build apk --release \
  --dart-define=FEED_URL=https://smoniz.github.io/apdio-calendar/ \
  --dart-define=FEED_PUBLIC_KEY=6EY5dw9Y8n/gLMSwCPHUwxBIbDJQl7vW2TGBIou5+Jk= \
  --dart-define=PROPOSAL_EMAIL=apdio.vp.communication@euro-online.org
```

`PROPOSAL_EMAIL` is optional. When set, the app shows "Propose an event", which
opens the person's own email app with a message to fill in and send to that
address. The app itself sends nothing; a moderator turns the proposal into an
event file.

The build signs with the upload keystore named in `app/android/key.properties`
(`storeFile`, `storePassword`, `keyAlias`, `keyPassword`). That file and the
keystore are never committed; keep the keystore outside the repository and keep a
backup of it and of its password. Android installs an update only when it is
signed with the same key as the installed app. Without `key.properties` the
build is signed with the debug key and must not be distributed.

## Browser version (for testers)

The same code also builds as a website, so people can try the app without
installing anything: <https://smoniz.github.io/apdio-calendar/app/>. The
Publish workflow builds it in a job that never sees the signing key and serves
it next to the feed. To build it by hand:

```
cd app
flutter build web --release --base-href /apdio-calendar/app/ \
  --dart-define=FEED_URL=https://smoniz.github.io/apdio-calendar/ \
  --dart-define=FEED_PUBLIC_KEY=6EY5dw9Y8n/gLMSwCPHUwxBIbDJQl7vW2TGBIou5+Jk= \
  --dart-define=PROPOSAL_EMAIL=apdio.vp.communication@euro-online.org
```

It verifies the feed signature like the phone app and keeps favourites in the
browser only. It differs from the phone app in these ways:

- No reminders, and no "Add to calendar" button.
- No offline copy: the feed is downloaded and verified on every visit.
- The check that refuses an older signed feed lasts only while the page is open.

It is a way to try the screens, not a replacement for testing on a phone.

## Security setup on GitHub

These settings live on GitHub, not in the files.

Set up for the pilot (decisions of 2026-12-21):

- The repository is under the owner's personal account. The owner is the only
  code owner in [.github/CODEOWNERS](.github/CODEOWNERS).
- The `publish` environment holds the signing key as the secret
  `APDIO_SIGNING_KEY` and requires the owner's approval for every publish.
- `main` is protected: pull request required, the `validate` and `app` checks
  must pass, no force pushes. The owner can bypass this in an emergency.
- GitHub Pages serves the feed, with "GitHub Actions" as the source, at
  <https://smoniz.github.io/apdio-calendar/>.
- The app accepts only feeds signed with the public key
  `6EY5dw9Y8n/gLMSwCPHUwxBIbDJQl7vW2TGBIou5+Jk=`.

Still to do before a public store release:

- Decide the final home of the feed: an organisation owned by APDIO, or an APDIO
  web address in front of the feed. The feed address is compiled into the app, so
  it must be final before the app reaches the stores.
- In an organisation: require two-factor authentication for all members, give
  `events/` to a moderators team and the rest to a maintainers team, require one
  approval from a code owner, and remove the bypass for administrators.
- GitHub Pages cannot set response headers such as HSTS; a CDN such as Cloudflare
  Pages can.
- Enable Dependabot for `pip` and `github-actions`. Actions are pinned to commit hashes.

## Before the first public release

- Confirm the right to publish the three event pictures copied from apdio.pt on
  2026-12-21. Until then they stay out of the repository, in the local folder
  `pending-images/` (ignored by Git), each with the lines to put back in its
  event file. Events without a picture show a placeholder icon.
- Have the organisers review the translated descriptions, marked with a comment
  in each event file.

## Not built yet

- Deep links from shared event pages into the app (needs the final feed domain).
- Store setup: release signing keys, privacy labels. The app icon and the app bar
  symbol were cut from the 500 px logo on apdio.pt; replace them with the official
  vector artwork before release.
- Hardening of release builds: code obfuscation, certificate pinning.
- The web form that turns an organiser's submission into a pull request.
- Push notifications for new events (needs a decision: it makes Google a data processor).
- Recurring events (RRULE).
