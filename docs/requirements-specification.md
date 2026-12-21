# APDIO Calendar App: Requirements specification

Dec 21, 2026 · @Sam

## Introduction

The APDIO Calendar app is a native Android and iOS app that gathers every Operational Research (OR) event relevant to the Portuguese community in one searchable, filterable calendar, modelled on the [MIT Events Calendar](https://calendar.mit.edu/).

**Purpose.** Today APDIO publishes events as WordPress blog posts with no types, filters, dates in a structured form or calendar export. Members miss deadlines (abstract submission, early registration) and partner events (EURO, IFORS, ECCO) are scattered across many sites. The app fixes that.

**Scope.**

- In scope: event discovery (list, calendar, search, filters), event detail, save to device calendar, reminders and push notifications, favourites, event submission by organisers, an admin back office, and a public read API with ICS feeds.
- Out of scope for v1: online payment of conference fees, abstract or paper submission (stays on each conference system), full membership management, chat or social networking, and any integration with the apdio.pt website (no embedded widget, shared content or content import). The app is standalone in this phase.

**Stakeholders.**

| Stakeholder | Interest |
| --- | --- |
| APDIO board (Corpos Diretivos) | Owner; visibility of the society; member engagement |
| APDIO members (individual, student, collective) | Find events, deadlines and member discounts |
| Event organisers (universities, research centres, IO congress committees) | Publish and promote events |
| Wider OR community and public | Discover OR events in Portugal |
| Developer and maintainer | Build, host and support the app |

**Glossary.**

- **OR / IO**: Operational Research / Investigação Operacional.
- **IO congress**: APDIO’s national congress series (IO2027 is the XXV edition).
- **EURO / IFORS**: European and international federations of OR societies; APDIO is their Portuguese member.
- **ICS / iCal**: standard calendar file and feed format (RFC 5545).
- **CMS**: content management system; apdio.pt runs WordPress.

## Context

**APDIO.** The [Associação Portuguesa de Investigação Operacional](https://www.apdio.pt/a-apdio/) was founded in 1978 and is the national member of IFORS and EURO. Its statutes task it with promoting OR through courses, seminars and conferences. Recent and upcoming items on its [news and events page](https://www.apdio.pt/noticias-e-eventos-2/) include:

| Event | Type | Date | Place |
| --- | --- | --- | --- |
| [IO2027, XXV Congresso APDIO](https://www.apdio.pt/blog/2026/11/08/io2027-xxv-congresso-da-associacao-portuguesa-de-investigacao-operacional/) | National congress | 21 to 23 Mar 2027 | Leiria |
| OR Applications in Healthcare | Workshop | 6 Nov 2026 | Coimbra |
| 3rd Food Waste Workshop | Workshop (supported) | 20 to 22 Sep 2026 | Porto |
| [Optimization 2026](https://www.apdio.pt/blog/2026/04/10/optimization-2026/) | International conference | 20 to 22 Jul 2026 | ISEG, Lisbon |
| 2026 APDIO Workshop: Optimization Software & Practice | Workshop | 2026 | Not stated |
| ECCO XXXIX-CO 2026 | EURO working group conference | 2026 | Not stated |
| Boletim APDIO 73 | Newsletter | 30 Mar 2026 | Online |

Membership has three tiers ([Adesão](https://www.apdio.pt/adesao/)): individual (€40/year + €10 joining fee), student (€15/year) and collective (€250/year). Benefits include reduced conference fees and the Boletim. There is no member login; joining is by form, bank transfer and email.

**Current gaps the app must close.**

- Events are blog posts with no event type, structured dates, location data or tags.
- No calendar view, filtering, search by topic or export to a personal calendar.
- No reminders for deadlines (calls for papers, early registration).
- Partner events (EURO, IFORS, ECCO, ALIO) live on other sites.
- The site is mainly Portuguese while many events are in English.

**Reference: MIT Events Calendar.** [calendar.mit.edu](https://calendar.mit.edu/) runs on the Localist platform. The features worth carrying over:

| MIT feature | Adopt for APDIO | Notes |
| --- | --- | --- |
| Featured events carousel | Yes | Highlights IO congress and flagship events |
| List view in small, medium and large layouts; month date picker | Yes | Add week and agenda views for mobile |
| Filters: date range, in-person or virtual, event type, interest, audience, school | Yes | Map to APDIO taxonomies (FR-05) |
| Sort by date, name, popularity; hide recurring events | Yes |  |
| Explore by locations, departments, groups | Adapted | Locations, organisers, EURO working groups |
| Event page: date, time zone, location, type, cost, Register, I’m Interested, Share | Yes | Add deadlines and member price |
| Save to Google, iCal, Outlook, RSS; subscribe to filtered results | Yes | ICS feed per filter |
| Social sharing to Facebook, X, LinkedIn | Yes | Native share sheet |
| Sign in by SSO (Google, Facebook, X, LinkedIn) | Partly | Google, Apple and email; Apple is required on iOS when other social logins exist |
| Event submission by authorised users only | Yes | Organiser role with moderation |
| Exhibits tab, separate calendars (IAP) | Adapted | Separate “Calls and deadlines” tab |

## Users and personas

Five roles cover every user; visitors need no account, so the app is useful from first launch.

| Role | Example | Main goals | Account |
| --- | --- | --- | --- |
| Visitor | Industry engineer curious about OR | Browse, search, save to calendar | None |
| Member | PhD student, individual or collective member | Favourites, reminders, member prices, deadlines | Email, Google or Apple |
| Organiser | Conference chair, research centre secretary | Submit and update events, see interest counts | Invited by admin |
| Moderator | APDIO board member | Approve, edit, feature or reject events | Assigned by admin |
| Administrator | APDIO webmaster | Manage taxonomies, users, push campaigns, settings | Assigned |

**Personas.**

- **Inês, PhD student in Coimbra.** Wants every OR summer school and student prize deadline, filtered to “Students”, with a push 7 days before abstract deadlines.
- **Prof. Rui, IO congress chair.** Needs to publish IO2027 once, update the programme, and push an alert to everyone who marked “I’m interested”.
- **Ana, logistics analyst at a company with collective membership.** Browses applied workshops in Porto and Lisbon and adds them to Outlook.

## Functional requirements

The app needs 37 functional requirements in seven areas; 20 are Must for the first release. Priorities use MoSCoW and can be changed in the table.

| ID | Area | Requirement | Priority |
| --- | --- | --- | --- |
| FR-01 | Discovery | Home screen with an admin-curated featured carousel (e.g. IO congress) and the next upcoming events | Must |
| FR-02 | Discovery | Agenda list view (default) and month view with event dots per day; tapping a day lists its events | Must |
| FR-03 | Discovery | Week view and a compact or detailed list layout toggle | Should |
| FR-04 | Discovery | Full-text search across title, description, organiser, speakers, location and tags, in PT and EN | Must |
| FR-05 | Discovery | Filters combinable with AND: date range; format (in-person, online, hybrid); event type; topic; audience; organiser type; region; language; cost (free, paid, member discount). Taxonomies in section Data model | Must |
| FR-06 | Discovery | Sort by date, name or popularity; option to hide repeats of recurring events | Should |
| FR-07 | Discovery | Save a filter set and subscribe to it as an ICS feed in an external calendar | Should |
| FR-08 | Discovery | Explore pages per location, organiser and EURO working group | Could |
| FR-10 | Event detail | Event page shows title, type, start and end with time zone, venue with map, online link, rich description, organiser, speakers, prices (member, non-member, student), registration link, images, attachments, tags and language | Must |
| FR-11 | Event detail | Important dates per event (call for papers, abstract deadline, early-bird end, registration close), each addable to calendar and with its own reminder | Must |
| FR-12 | Event detail | Add to calendar: native device calendar, Google, Outlook and ICS download | Must |
| FR-13 | Event detail | Open the venue in Apple Maps or Google Maps for directions | Must |
| FR-14 | Event detail | Share through the native share sheet with a deep link (iOS Universal Links, Android App Links) and a web fallback page | Must |
| FR-15 | Event detail | “I’m interested” button with a public count | Should |
| FR-16 | Event detail | Register button opens the external registration page in an in-app browser | Must |
| FR-17 | Event detail | Multi-day programme with sessions and a personal agenda built from chosen sessions | Could |
| FR-20 | Account | All browsing, search and calendar export work without an account | Must |
| FR-21 | Account | Sign in with email and password, Google, and Sign in with Apple | Must |
| FR-22 | Account | Favourites (saved events) synced across devices | Must |
| FR-23 | Account | Follow topics, organisers or event types for a personalised “For you” feed | Should |
| FR-24 | Account | Link the account to an APDIO membership (verified by an admin against the member list) to show member prices and member-only events | Could |
| FR-25 | Account | Delete account and personal data from inside the app | Must |
| FR-30 | Notifications | Push reminder before a saved event and before each followed deadline; default 1 day, user can pick 1 hour, 1 day or 1 week | Must |
| FR-31 | Notifications | Push when a new event matches a followed topic or organiser | Should |
| FR-32 | Notifications | Admin broadcast push, targetable by topic, audience or interested users of an event | Should |
| FR-33 | Notifications | Notification settings per category; ask for OS permission only when the user first saves an event | Must |
| FR-40 | Organisers | Organisers submit and edit events in the app and in a web form; states Draft, Pending, Published, Rejected, Cancelled | Must |
| FR-41 | Organisers | Moderation queue: approve, edit or reject with a reason sent by email | Must |
| FR-42 | Organisers | A change of date, venue or status on a published event notifies users who saved it or marked interest | Should |
| FR-43 | Organisers | Recurring events (e.g. weekly seminar series) using iCalendar RRULE, with per-occurrence exceptions | Should |
| FR-44 | Organisers | Bulk import from ICS or CSV files | Could |
| FR-50 | Administration | Web back office to manage events, featured items, taxonomies, users and roles | Must |
| FR-51 | Administration | Statistics per event: views, saves, interested, calendar adds, registration clicks | Should |
| FR-52 | Administration | Every event can hold PT and EN text; app UI in Portuguese (Portugal) and English, following the device language | Must |
| FR-60 | Integrations | Public ICS feeds so users can subscribe in their own calendars, and a read-only REST API for the app | Should |
| FR-61 | Integrations | Aggregate partner calendars (EURO, IFORS) through their feeds where available | Could |
| FR-62 | Integrations | In-app payment of registration or membership fees | Won't (v1) |

## Non-functional requirements

The app must run on the last two major versions of each OS, open in under 2 seconds and stay readable offline.

| ID | Quality | Requirement |
| --- | --- | --- |
| NFR-01 | Platforms | iOS and iPadOS 17 or later; Android 10 (API 29) or later; phone first, tablet layout supported |
| NFR-02 | Technology | One cross-platform codebase (Flutter or React Native) recommended to keep cost low for a volunteer-run society; native modules for calendar, maps and push |
| NFR-03 | Performance | Cold start under 2 s on a mid-range device; event list renders in under 1 s from cache; API p95 under 300 ms |
| NFR-04 | Offline | Last synced events, favourites and reminders available offline; changes sync when online |
| NFR-05 | Accessibility | WCAG 2.2 AA; supports VoiceOver and TalkBack, dynamic text size, 4.5:1 contrast, touch targets of 44 pt or more |
| NFR-06 | Privacy | GDPR compliant: privacy policy, consent for analytics, data export and deletion, data hosted in the EU, minimal personal data |
| NFR-07 | Security | HTTPS only; OAuth 2.0 / OpenID Connect; role-based access for organiser, moderator and admin; OWASP MASVS baseline |
| NFR-08 | Availability | Back end 99.5% monthly uptime; daily backups kept 30 days |
| NFR-09 | Scalability | Handle 5,000 users and 1,000 events a year with room for 10x without redesign |
| NFR-10 | Localisation | Portuguese (Portugal) and English; dates, times and currency in pt-PT format; time zone Europe/Lisbon by default, converted for users abroad |
| NFR-11 | Store compliance | Meets Apple App Store and Google Play rules: Sign in with Apple, in-app account deletion, privacy labels and data safety form |
| NFR-12 | Branding | APDIO logo and colours; light and dark mode |
| NFR-13 | Maintainability | Content managed without developer help; automated tests and CI builds for both stores; documented API |
| NFR-14 | Analytics | Privacy-friendly, consent-based usage analytics (screens, searches, saves) |

## Data model and integrations

The core is an Event with its Occurrences and Important dates, tagged by five taxonomies that admins can edit.

**Entities.**

| Entity | Key fields |
| --- | --- |
| Event | id, title (pt, en), summary, description, type, format, status, organiser, venue, online URL, registration URL, prices (member, non-member, student), language, audience\[\], topics\[\], images, attachments, featured flag, created by, updated at |
| Occurrence | event id, start, end, time zone, all-day flag, RRULE, exceptions |
| Important date | event id, kind (call for papers, abstract, full paper, early bird, registration close, notification of acceptance), date, note |
| Session | event id, title, start, end, room, speakers\[\] |
| Organiser | name, type (APDIO, member institution, partner society, company), logo, website, contact email |
| Venue | name, address, city, district, country, latitude, longitude |
| User | id, name, email, auth provider, role, language, membership link, notification settings |
| Favourite / Interest | user id, event id, reminder offset |
| Saved filter | user id, filter JSON, ICS token |

**Taxonomies (starting values).**

- **Event type:** National congress (IO), Conference, Workshop, Seminar, Summer or winter school, Course or training, Webinar, Prize or award call, Call for papers, General assembly, Newsletter (Boletim).
- **Topic:** Optimisation, Combinatorial optimisation, Scheduling, Logistics and supply chain, Healthcare, Energy, Data science and machine learning, Simulation, Multicriteria decision, Game theory, Education in OR. To be confirmed by the board.
- **Audience:** APDIO members, Students, Researchers, Industry, General public.
- **Organiser type:** APDIO, APDIO-supported, EURO / IFORS / working group, Member institution, Other.
- **Region:** Norte, Centro, Lisboa, Alentejo, Algarve, Açores, Madeira, Online, International.

**Integrations.**

- **Device calendars:** iOS EventKit and Android CalendarContract; ICS (RFC 5545) for Google and Outlook.
- **Push:** Apple Push Notification service and Firebase Cloud Messaging.
- **Maps:** Apple Maps and Google Maps by deep link; no paid map SDK needed.
- **Website:** no integration with apdio.pt in this phase; the app and its back office are standalone.
- **Auth:** OpenID Connect for Google and Apple; email with verification.
- **Hosting options:** a managed back end (for example Firebase or Supabase) or a licensed calendar platform such as Localist, which powers the MIT calendar and offers its own app; compare in the open questions.

## MVP scope, roadmap and open questions

The MVP is the 20 Must requirements, proposed to reach both stores in time for IO2027 in Leiria (21 to 23 Mar 2027), which serves as the pilot. The phases below are a proposal to be sized with the chosen developer.

*Diagram: The MVP ships in time to pilot at IO2027 (proposed roadmap · 4 phases, 2 gates)*

The MVP phase is about 12 weeks, so the platform decision in January is the gate that decides whether IO2027 is reachable.

**Acceptance criteria for the MVP.**

- A visitor finds IO2027 by search or the “Conference” filter in under 3 taps and adds it to the device calendar.
- A member saves an event, receives a push reminder 1 day before, and sees the favourite on a second device.
- An organiser submits an event; a moderator approves it; it appears in the app and in the ICS feed within 5 minutes.
- All screens pass VoiceOver and TalkBack checks and display in pt-PT and EN.
- The app is approved on the Apple App Store and Google Play.

**Open questions.**

- [ ] Build custom or license a platform such as Localist (cost versus control)?
- [ ] Who moderates events, and what response time is acceptable?
- [ ] When should integration with apdio.pt (news, Boletim, calendar widget) be reconsidered? It is out of scope for now.
- [ ] Are member-only events or member prices needed in v1, and can APDIO share a member list for verification under GDPR?
- [ ] Which partner calendars (EURO, IFORS, ECCO) publish feeds that can be aggregated?
- [ ] Budget, hosting owner and who publishes the store accounts (APDIO as legal entity on Apple and Google developer programmes)?
- [ ] Final list of OR topics for the Topic taxonomy.
- [ ] Is IO2027 a fixed launch target?

**Sources** (opened 21 Dec 2026): [MIT Events Calendar](https://calendar.mit.edu/), [APDIO home](https://www.apdio.pt/), [A APDIO](https://www.apdio.pt/a-apdio/), [Notícias e Eventos](https://www.apdio.pt/noticias-e-eventos-2/), [Adesão](https://www.apdio.pt/adesao/).
