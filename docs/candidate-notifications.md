# Candidate in-app notifications

A candidate sees their notifications in the mobile app (bell icon on Home), and gets a push
notification on their phone for each one.

## The switch

Admin → Notifications turns notifications on or off for every candidate: the bell
and the push. It starts **off**. While off, the app hides the bell, nothing is
pushed and staff cannot send messages; progress notifications are still recorded and
appear (unread) once it is on. They are not pushed later.

## Who can use the admin page

The `manage_app_notifications` permission: developers only by default. A
developer can grant it to another role on the Roles screen.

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

## Candidate page

The Notifications tab (same permission) lists that candidate's notifications with
whether each was read, and can send a message to them.

## Automatic progress notifications

Only news the candidate can use. Every one opens a screen when tapped.

| When | Notification |
| --- | --- |
| Registered | upload your documents |
| A document or bank detail is rejected | upload it again |
| Documents verified | documents verified |
| Medical stage entered without a date | medical is next |
| Medical appointment booked or changed | the date |
| Medical result | fit, or unfit (also a later fit after unfit) |
| Fee stage | fee due, then fee received |
| QVC appointment booked or changed | the date |
| QVC result | passed, re-medical needed, or not approved |
| E-number received | next: biometrics |
| Visa processing; case sent for visa stamping | visa progress |
| Visa decision | issued or not approved |
| Protection call; protection completed | the date; ticket and flight next |
| Ticket handover; flight details or changes | ticket and flight |
| Mobilized | mobilization complete |

Nothing is sent for steps that are only staff work: documents uploaded or under
review (the "documents received" SMS still goes out), E-number processing or
requested, biometrics completed, visa stamping case prepared, documents shared
with Qatar BU, and a QVC no-show.

Events with a progress SMS are recorded by `CandidateSms::ScheduleDelivery`, even
when that SMS or all progress SMS are switched off in App Settings. The others are
recorded by `CandidateNotifications::StageNotice`.

Silent workflow moves, workflow corrections saved without telling the candidate,
inactive candidates, manual SMS, bulk SMS and custom SMS create none. A candidate
whose approved GAMCA/Wafid report moves them past the medical gets no medical
notification; they hear about the fee.

Notifications start with the release; earlier events are not back-filled.

## Wording

`config/locales/candidate_notifications.{en,ur}.yml`. It is separate from the SMS
wording, which lives in send.pk, and needs the client's approval.

## Push notifications

Android only (the app is not on the Apple App Store). Sent through Amazon SNS to
Firebase Cloud Messaging.

- The app registers its token with `PUT /api/v1/candidate/push_device` after sign-in
  and consent, once the candidate has allowed notifications. The entry belongs to that
  app session: signing out, a revoked session or an expired one stops pushes.
- Each new notification queues `PushNotifications::DeliveryJob`. It sends the same
  title and body as the in-app list, in the language that phone's app is shown in, with the
  notification's id and the screen to open. This includes medical, QVC and visa
  results in full (client side decision, Dec 2026), which are readable on a locked phone.
- Nothing is pushed for a notification already read, an inactive candidate, or while
  the switch is off. A busy or unreachable SNS is retried a few times; a phone whose
  app was removed is forgotten.

### In the app (Android)

- While the switch is on, the app first explains what it will send, then shows
  Android's permission question. The explanation is shown once; "Not now" is
  respected, and notifications allowed later in the phone's settings are picked
  up the next time the app is opened.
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

- Shown: the pop-up, then Android's question when the candidate taps Allow.
- Hidden: no pop-up; the app asks Android's question straight away. Push delivery, the bell and
  messages are unaffected.
- It appears only while app notifications are switched on, and a candidate who has answered is
  not asked again, even if the wording or the switch changes later.
- The button labels (Allow, Not now) are part of the app. App builds from before this change show
  their own built-in wording and ignore the setting.
- `GET`/`PATCH /api/v1/admin/push_permission_prompt` need `manage_reference_data` (developer-only).
  Both languages are required (title up to 80 characters, message up to 300). Changes are audited.
- Until it is first saved, the default wording in `PushPermissionPromptSetting` is served.

### Server setup

- `SNS_ANDROID_PLATFORM_APPLICATION_ARN`: the SNS platform application for Firebase.
  Blank sends nothing.
- AWS credentials or an instance role allowed to `sns:CreatePlatformEndpoint`,
  `sns:Publish` to its endpoints and, to re-enable a phone that was disabled,
  `sns:SetEndpointAttributes`.

## Not built yet

Scheduled reminders (QVC, protection and flight days).
