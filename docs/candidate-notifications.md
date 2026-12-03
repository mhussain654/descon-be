# Candidate in-app notifications

A candidate sees their notifications in the mobile app (bell icon on Home).

## The switch

Admin → Notifications turns the bell on or off for every candidate. It starts
**off**. While off, the app hides the bell and staff cannot send messages;
progress notifications are still recorded and appear (unread) once it is on.

## Who can use the admin page

The `manage_app_notifications` permission: developers only by default. A
developer can grant it to another role on the Roles screen.

## Messages written by staff

Admin → Notifications → send a message to all active candidates, a country
and/or workflow stage (limited to the staff member's selected campaign), or up
to 100 candidates picked in one searchable box. Only the English message is required: titles and
Urdu are optional. A candidate sees one language, the one chosen in the app. It
appears in the app's list only; tapping it marks it read. Sent messages cannot be
edited or recalled, and are kept in `app_announcements` with the sender and
audience.

## Candidate page

The Notifications tab (same permission) lists that candidate's notifications with
whether each was read, and can send a message to them.

## Automatic progress notifications

- Every automatic progress SMS event (`CandidateSms::ScheduleDelivery`), even
  when that SMS or all progress SMS are switched off in App Settings.
- Entering `verified`, `fee_pending`, `fee_paid` or `mobilized`
  (`CandidateWorkflows::TransitionSideEffectRecorder`).

Silent workflow moves, workflow corrections saved without telling the candidate,
inactive candidates, manual SMS, bulk SMS and custom SMS create none.

Notifications start with the release; earlier events are not back-filled.

## Wording

`config/locales/candidate_notifications.{en,ur}.yml`. It is separate from the SMS
wording, which lives in send.pk, and needs the client's approval.

## Not built yet

Stage 2: phone pop-ups (push) when the app is closed, for both progress
notifications and staff messages. The switch above is meant to cover them too;
today it controls only the in-app bell and list. Later: scheduled reminders.
