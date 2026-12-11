# Candidate in-app notifications

A candidate sees their notifications in the mobile app (the header bell or the Notifications tab), and can get a push
notification on their phone. Developers choose which events do which (see below).

## The switch

Admin → Notifications turns notifications on or off for every candidate: in the app
and the push. It starts **off**. While off, the app shows no bell and no tab, nothing is
pushed and staff cannot send messages; progress notifications are still recorded and
appear (unread) once it is on. They are not pushed later.

While on, the same card chooses where the app shows them, each on its own:

| Switch | Where | Starts |
| --- | --- | --- |
| Bell at the top of each tab page | the bell in the header of Home, Documents, My Journey and Profile, with the unread count | on |
| Tab in the bottom bar | a **Notifications** tab between My Journey and Profile, with the unread count | off |

With both off, pushes still arrive and tapping one opens its screen, but the app has no
way to browse the list. The app reads these with its notification list (`meta.show_bell`,
`meta.show_tab`), so a change appears when the app next loads the list, without a new release.
App builds from before this change have no tab and keep showing the bell, on Home only,
whenever notifications are on.

## Who can use the admin page

`manage_app_notifications` controls sending messages, message history and candidate
notification history. `manage_app_notification_settings` separately controls the
Settings tab and changing the app notification switches. Both are developer-only by
default; a developer can grant either permission to another role later.

## Messages written by staff

Admin → Notifications → send a message to all active candidates, a country
and/or workflow stage (limited to the staff member's selected campaign), or up
to 100 candidates picked in one searchable box. The message can be written three ways:

| Written | Who sees what |
| --- | --- |
| English only | everyone gets the English message |
| Urdu only | everyone gets the Urdu message |
| English and Urdu | each candidate gets the language chosen in their app |

Titles are optional. A title needs the message in the same language; with both
messages and only one title, that title is shown with both. The message appears in
the app's list and as a push; tapping it marks it read. Sent messages cannot be
edited or recalled, and are kept in `app_announcements` with the sender and
audience.

The admin page has **Send message** and **Message history** for staff with the message
permission, plus **Settings** only for staff with the separate settings permission.
The Send message tab also shows
the latest sent message. History is limited to the staff member's selected campaign;
each complete row and its Details action open a dedicated message page
(`GET /api/v1/admin/app_announcements/{id}`). That page lists who received it:
candidate name (linking to their page), mobile number, CNIC, sent time and sender. The message
wording and recipient count are shown once above the recipient table
(`GET /api/v1/admin/app_announcements/{id}/recipients`). Each recipient's notification
carries `app_announcement_id`.

## Candidate page

The Notifications tab (same permission) lists that candidate's notifications with
whether each was read, and can send a message to them.

## Automatic notifications

Developers manage them in the admin under **Advanced settings → Notifications**. For each event
there are two switches, **In app** (the app's notification list and bell) and **Phone push**, and
its English and Urdu wording. Either switch works on its own. A change applies to events from
then on and needs neither a deploy nor an app release. The master switch above still applies,
and no SMS is affected.

Only 13 are on (both switches) until a developer changes them, marked **on** below. The rest are
off. Every one opens a screen when tapped, except the profile photo ones.

| Group | On by default | Off by default |
| --- | --- | --- |
| Registration and documents | document or bank detail rejected; all documents verified | registered; documents received for review; a document or bank detail approved; profile photo approved; profile photo rejected; campaign nomination |
| Medical | appointment booked; appointment changed | medical is next (no date yet); fit; unfit; not required; GAMCA / Wafid report accepted (Saudi Arabia) |
| Fee | fee due; fee received | payment voucher expired (fee still due); payment failed |
| Qatar Visa Center | appointment booked; appointment changed | documents shared with the Qatar business unit; passed; re-medical needed; not approved; appointment missed |
| Visa | visa issued; visa not approved | E-number processing, requested, received; biometrics done; stamping case prepared; visa processing; case sent for stamping |
| Travel | protection call; flight details; flight details changed | ticket and flight next; ticket handover; mobilization complete |

Events with a progress SMS are raised by `CandidateSms::ScheduleDelivery`, even when that SMS or
all progress SMS are switched off in App Settings. Other stage changes are raised by
`CandidateNotifications::StageNotice`; document, bank detail and profile photo decisions, the
medical skip and payment failures or expiry by their own services. All go through
`CandidateNotifications::Record`, which applies the switches
(`CandidateNotifications::Catalog` lists the events and the defaults).

Silent workflow moves, workflow corrections saved without telling the candidate,
inactive candidates, manual SMS, bulk SMS and custom SMS create none.

Saudi Arabia's GAMCA / Wafid medical uses the same medical events as other countries (appointment,
fit, unfit and so on). It has one of its own: a candidate whose uploaded GAMCA / Wafid report is
approved passes the medical without one being booked, which only **GAMCA / Wafid report
accepted** announces. They then hear about the fee.

Earlier events are not back-filled, including after an event is switched on.

Not covered: training videos, timed reminders and custom automatic SMS.

### Wording

The built-in wording is in `config/locales/candidate_notifications.{en,ur}.yml`. It is separate
from the SMS wording, which lives in send.pk, and needs the client's approval.

A developer's own wording replaces it, per event and language (title up to 80 characters,
message up to 300). Wording is applied when a notification is read, so it also changes how
earlier notifications of that event read. An empty field, or **Use built-in wording**, goes back.

A message may include only the values its built-in message has (such as `%{date}`); the admin
lists them. Those events also have a second message for when a value is unknown. Titles and
that second message take no values.

### Admin API

`GET /api/v1/admin/candidate_notification_settings` and `PATCH .../{message_code}` need
`manage_reference_data` (developer-only). Changes are audited
(`candidate_notification_setting_updated`). A row is stored in
`candidate_notification_settings` only once an event has been changed.

A notification with **In app** off but **Phone push** on is stored with `listed = false`: it is
pushed, but is in neither the candidate's list nor the unread count.

## Push notifications

Android and iPhone. Sent through Amazon SNS: to Firebase Cloud Messaging for Android
phones and to Apple's push service (APNs) for iPhones. Each phone registers with its
platform (`android` or `ios`); a platform without its SNS application set gets nothing.

- The app registers its token with `PUT /api/v1/candidate/push_device` after sign-in
  and consent, once the candidate has allowed notifications. The entry belongs to that
  app session: signing out, a revoked session or an expired one stops pushes.
- Each new notification with **Phone push** on (and every staff message) queues
  `PushNotifications::DeliveryJob`. It sends the same
  title and body as the in-app list, in the language that phone's app is shown in, with the
  notification's id and the screen to open. This includes medical, QVC and visa
  results in full (client side decision, Dec 2026), which are readable on a locked phone.
- Nothing is pushed for a notification already read, an inactive candidate, or while
  the switch is off. A busy or unreachable SNS is retried a few times; a phone whose
  app was removed is forgotten.

### In the app

iPhones work the same way, except that iOS asks its own question only once: after a
refusal the candidate can allow notifications only in the phone's settings.

- While the switch is on, the app first explains what it will send, then shows
  Android's permission question (see the pop-up below). Notifications allowed later
  in the phone's settings are picked up the next time the app is opened.
- Tapping a push opens the screen for it (documents, payment or status; a staff
  message opens the notification list) and marks it read.
- Signing out clears the app's notifications from the phone.
- The build needs `mobile/google-services.json` (linked in `app.json`), so push
  works only in a build made after it was added, not in Expo Go.

### The "allow notifications" pop-up

Before Android asks for permission, the app shows its own pop-up. Developers edit it in the admin
under **Advanced settings → App pop-up**: whether it is shown, and its title and message in English
and Urdu. A saved change needs neither a deploy nor an app release. The app reads it with its
notification list (`meta.push_prompt`).

- Shown: **Allow** goes on to Android's question. **Not now** (also Android's back button or a tap
  outside) closes it until the next time the app is started, not each return from the background.
  There is deliberately no "never" choice, so a mistaken tap cannot cut a candidate off.
- Hidden: no pop-up; the app asks Android's question straight away, once. Push delivery, the bell
  and messages are unaffected.
- It appears only while app notifications are switched on, on each start of the app until they are
  allowed. After refusing Android's own question twice, Android no longer lets the app ask, so the
  pop-up stops too; the candidate can still allow notifications in the phone's settings.
  Closing Android's question without answering is not a refusal, so the pop-up returns.
- The button labels (Allow, Not now) are part of the app. Each text is set in the Urdu or
  English font by the script it is written in, so Urdu typed into an English field still reads
  correctly. App builds from before this change show their own built-in wording and ignore the
  setting.
- `GET`/`PATCH /api/v1/admin/push_permission_prompt` need `manage_reference_data` (developer-only).
  Both languages are required (title up to 80 characters, message up to 300). Changes are audited.
- Until it is first saved, the default wording in `PushPermissionPromptSetting` is served.

### Server setup

- `SNS_ANDROID_PLATFORM_APPLICATION_ARN`: the SNS platform application for Firebase.
  Blank sends nothing to Android phones.
- `SNS_IOS_PLATFORM_APPLICATION_ARN`: the SNS platform application for Apple (APNs), made
  in the SNS console with the push key (`.p8`), its Key ID, the Team ID and the bundle ID
  `com.descon.mpsconnect` (the iPhone app's ID; Android's is `com.mps.connect`). Use the APNS type (not APNS_SANDBOX): TestFlight and App Store builds
  use Apple's production service. Blank sends nothing to iPhones.
- AWS credentials or an instance role allowed to `sns:CreatePlatformEndpoint`,
  `sns:Publish` to its endpoints and, to re-enable a phone that was disabled,
  `sns:SetEndpointAttributes`.

## Not built yet

Scheduled reminders (QVC, protection and flight days).
