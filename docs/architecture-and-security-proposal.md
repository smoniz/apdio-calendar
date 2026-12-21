# APDIO Calendar App: Architecture and security proposal

Dec 21, 2026 · @Sam

## Recommendation

Build one Flutter app for Android and iOS on top of an APDIO-owned API back end hosted in the EU, with a separate admin web app, and verify it against OWASP MASVS 2.1 with the L2 profile. This gives native-grade performance from one codebase, keeps APDIO’s data and accounts under its own control, and makes security testable by an external auditor.

- **App:** Flutter (Dart), one codebase, native modules only for calendar, push and attestation.
- **Back end:** containerised REST API (TypeScript with NestJS, or Kotlin with Spring Boot) on managed PostgreSQL, in an EU region.
- **Identity:** a standard OpenID Connect provider (self-hosted Keycloak or a managed service) with Google, Apple and email sign-in, and mandatory MFA for organisers, moderators and admins.
- **Edge:** CDN and web application firewall in front of the API and the public ICS feeds.
- **Security target:** MASVS 2.1 with the L2 profile for the app, OWASP ASVS 5.0 Level 2 for the API and admin web, plus device attestation (Play Integrity, App Attest) on write actions.

The event data itself is public, so the real assets are user accounts, the organiser and admin roles (a hijacked organiser account could publish fake events or push spam to every user), and the GDPR personal data.

## Options compared

Five app architectures and two back-end models fit the spec; Flutter with a custom API gives the best balance of cost, quality and control. Relative cost assumes the same feature set (the 20 Must requirements).

**App architecture.**

| Option | How it works | Relative build cost (estimate) | Strengths | Weaknesses | Fit |
| --- | --- | --- | --- | --- | --- |
| A. Fully native | Swift/SwiftUI for iOS, Kotlin/Jetpack Compose for Android, two codebases | 1.8x to 2x | Best platform integration and security APIs; no third-party runtime | Two teams, features drift between platforms, highest maintenance | Strong, but costly for a scientific society |
| **B. Flutter (recommended)** | One Dart codebase compiled to native ARM code with its own rendering engine | 1x | Same UI on both platforms, fast development, mature plugins for calendar, push and secure storage | Platform APIs sometimes need a native plugin; larger app size | Best balance |
| C. Kotlin Multiplatform | Shared business logic in Kotlin, native UI on each platform (or Compose Multiplatform) | 1.4x | Native UI and look; logic shared; good for regulated apps | Needs Kotlin and Swift skills; more setup | Good if the developer is a Kotlin shop |
| D. React Native (Expo) | JavaScript/TypeScript with native components | 1x | Large talent pool, web skills reuse, over-the-air updates | Dependency churn in the npm ecosystem; larger supply-chain surface | Good if the developer is a web shop |
| E. Licensed platform | Calendar SaaS (for example Localist, used by MIT) with its own branded app | Subscription, little build | Fastest to launch; vendor handles hosting and security | Data and features owned by the vendor; recurring cost; limited customisation for APDIO taxonomies and member pricing | Viable only if budget favours opex over ownership |

**Back-end model.**

| Option | Strengths | Weaknesses |
| --- | --- | --- |
| **Custom API + PostgreSQL (recommended)** | Full control of data model, roles, audit and GDPR; portable between cloud providers; easy to audit with ASVS | More to build and operate (mitigated by managed database and containers) |
| Backend-as-a-service (Firebase or Supabase) | Fast start; auth, push and database included; low cost at APDIO’s scale | Security rests on correctly written database rules; vendor lock-in; harder to audit server logic; Firebase data region must be pinned to the EU |

A BaaS back end is a sound lower-cost fallback if budget is tight, provided its security rules are reviewed and tested as code.

## Recommended architecture

All three clients pass through one edge layer to a single API; the database, files and secrets sit on a private network that no client can reach directly.

*Diagram: Every client reaches APDIO data only through the protected API (recommended architecture · 3 clients, 6 server parts, 3 external services)*

The API is the only component that reads or writes data; the identity provider issues tokens and the worker runs scheduled jobs. External services are called outbound only, so no inbound port is open apart from the edge.

## Security architecture

Security is layered so that no single failure exposes accounts or lets someone publish to every user; each control maps to a [MASVS 2.1](https://github.com/OWASP/owasp-masvs/releases) group or to ASVS for the server side.

**Main threats.**

1. Takeover of an organiser or admin account, then fake events or spam pushes to all users.
2. Credential stuffing and bot sign-ups against the login and submission endpoints.
3. Tampered or repackaged app calling the API, or API scraping beyond the public data.
4. Leak of personal data (emails, membership status, favourites) breaching GDPR.
5. Malicious content in submitted events (links, HTML, images) reaching users.
6. Supply-chain compromise through a third-party package or the CI pipeline.

**Controls by layer.**

| Layer | Control | Standard |
| --- | --- | --- |
| App storage | Tokens only in iOS Keychain and Android Keystore (encrypted secure storage); no personal data in logs; sensitive screens hidden in the app switcher; local cache holds public data only | MASVS-STORAGE |
| App crypto | No custom crypto; platform crypto APIs only; no secrets or API keys embedded in the binary | MASVS-CRYPTO |
| Authentication | OpenID Connect with Authorization Code + PKCE through the system browser; short-lived access tokens (15 min) with rotating refresh tokens; Sign in with Apple and Google; MFA (TOTP or passkeys) required for organiser, moderator and admin roles; optional biometric unlock | MASVS-AUTH, ASVS L2 |
| Network | TLS 1.2+ only (1.3 preferred); HSTS; App Transport Security and Android Network Security Config forbid cleartext; certificate pinning to the API’s public key with a backup pin | MASVS-NETWORK |
| Platform | Deep links validated (Universal Links, App Links with verified domains); WebView only for trusted pages with JavaScript bridges disabled; external registration links open in the system browser | MASVS-PLATFORM |
| Code | Dependencies pinned and scanned; minimum OS versions enforced; forced-update screen for vulnerable versions; input validated on the server, not only in the app | MASVS-CODE |
| Resilience | [Play Integrity](https://developer.android.com/google/play/integrity/overview) (standard requests) and Apple App Attest on sign-up, event submission and push-related actions, with tiered enforcement; code obfuscation (Dart split debug info, R8); jailbreak and root detection as a signal only | MASVS-RESILIENCE |
| Privacy | Data minimisation; consent before analytics; in-app data export and account deletion; accurate privacy labels and Data safety form; no advertising SDKs | MASVS-PRIVACY, GDPR |
| API | Role-based and object-level authorisation on every endpoint; rate limiting per IP and per account; schema validation; generic errors; CORS locked to APDIO domains | ASVS L2, OWASP API Top 10 |
| Content | Submitted HTML sanitised to an allow-list; images re-encoded and stripped of metadata; links checked against a blocklist; moderation before publishing | ASVS L2 |
| Push | Only moderators and admins can send broadcasts; every broadcast needs a second approver (four-eyes) and is logged | ASVS L2 |
| Infrastructure | EU region; database on a private network; secrets in a managed vault; encryption at rest; WAF and DDoS protection at the edge; least-privilege cloud roles; daily encrypted backups with restore tests | ASVS L2 |
| Monitoring | Central logs and an audit trail of admin actions kept 12 months; alerts on login anomalies, rate-limit spikes and role changes; crash reporting without personal data | ASVS L2 |

**Assurance.**

- Threat model reviewed at design and before each major release.
- Static analysis (SAST), dependency and secret scanning on every pull request.
- Automated mobile scan (MobSF or equivalent) on every release build.
- Independent penetration test of app, API and admin web before launch and once a year, against MASVS L2 and ASVS L2.
- Documented incident response plan, including GDPR breach notification to the CNPD within 72 hours.

## Engineering practices

Every change goes through review, automated tests and security scans before it reaches a store or production.

| Area | Practice |
| --- | --- |
| Source control | Private Git repository owned by APDIO; protected main branch; signed commits; pull requests need one reviewer |
| CI/CD | Pipeline builds, tests and scans each pull request; release builds signed in CI with keys held in a vault; Fastlane (or Codemagic) uploads to TestFlight and Google Play internal testing |
| Environments | Development, staging and production, fully separate (own database, keys and identity tenant); no production data in staging |
| Testing | Unit tests for business logic (80% coverage target), widget tests for screens, integration tests against staging API, accessibility checks with VoiceOver and TalkBack |
| Infrastructure as code | Terraform (or OpenTofu) for cloud resources; reviewed like application code |
| API contract | OpenAPI specification as the single source; client code generated from it |
| Releases | Staged rollout on Google Play and phased release on the App Store; feature flags for risky features; minimum-version check for forced updates |
| Observability | Structured logs, metrics and traces (OpenTelemetry); uptime checks; crash reporting (Sentry or Crashlytics) with personal data scrubbed |
| Ownership | Apple and Google developer accounts, domains, cloud account and code registered to APDIO as an organisation, not to an individual or the vendor |

## Next steps and decisions

- [ ] Board decides between custom build (options B to D) and a licensed platform (option E).
- [ ] Confirm budget, and whether the back end is custom API or BaaS.
- [ ] Register APDIO as an organisation on the Apple Developer Program (needs a D-U-N-S number) and Google Play Console.
- [ ] Choose the cloud provider and EU region; sign its data processing agreement.
- [ ] Write the threat model and the GDPR records of processing before development starts.
- [ ] Include MASVS L2 and ASVS L2 compliance and an independent pentest in the developer’s contract.

**Sources** (opened 21 Dec 2026): [OWASP MASVS releases](https://github.com/OWASP/owasp-masvs/releases), [Play Integrity API overview](https://developer.android.com/google/play/integrity/overview), [Flutter vs React Native vs Kotlin Multiplatform 2026](https://dev.to/syedali_dev/flutter-vs-react-native-vs-kotlin-multiplatform-2026-when-to-choose-each-535b) (opinion piece). Relative costs are estimates, not quotes.
