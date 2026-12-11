# Bulk stage update — plan (draft, 2026-12-11)

Staff move many candidates who are at the same stage to their next stage in one
action. Forward only: the next stage of each candidate's own process, as on the
candidate page. Nothing here changes the rules for a move. Each candidate goes
through the same checks and side effects as a single move.

## 1. Which stages can be done in bulk

A destination stage qualifies when everything staff enter is the same for the
whole group: a date, a centre, an outcome. It does not qualify when each
candidate needs their own file or their own unique value.

| Next stage (code) | Process | Staff enter (shared) | Bulk? |
|---|---|---|---|
| Medical appointment (`medical_pending`, `medical_appointment`, `gamca_medical_pending`) | all | centre, address, date, time (defaults from Medical appointment settings) | **Yes** |
| Medical result (`medical_completed`, `medical_fit`, `gamca_medical_completed`) | all | Fit or Unfit for the whole batch; result date, today by default and changeable | **Yes** |
| QVC appointment booked (`qvc_appointment_booked`) | Qatar | date, centre, address, time (QVC defaults) | **Yes** |
| QVC outcome (`qvc_completed_outcome_received`) | Qatar | approved / re-medical / rejected | **Yes** |
| E-number requested (`e_number_requested`) | KSA | nothing | **Yes** |
| Biometric completed (`biometric_completed`) | KSA | date | **Yes** |
| Visa stamping case prepared / sent | KSA | nothing (sent needs the fee paid, already checked) | **Yes** |
| Protection call (`protection_call`) | Qatar | status, date | **Yes** |
| Appeared for protection (`appeared_for_protection`) | all | date | **Yes** |
| Ticket handover (`ticket_handover`) | all | date (ticket reference is optional and left blank in bulk) | **Yes** |
| E-number received | KSA | a unique e-number per candidate | No |
| Visa issued / rejected | all | a visa copy file per candidate | No |
| Flight details uploaded | all | ticket file and flight per candidate | No |
| Mobilized (`mobilized`) | all | mobilized date, today by default (not in the future, not before the candidate's flight date) | **Yes** |
| Documents, Verified, Fee pending/paid, Visa processing, Qatar BU sharing, E-number processing | — | automatic moves | Not listed |

The allowed list is one constant in code (`BULK_STAGE_CODES`), so adding or
removing a stage later is a one-line change.

## 2. How a bulk move runs (backend)

- **Same path as a single move.** For each candidate the job calls the existing
  service (`TransitionService`, or `MedicalResults::RecordService` /
  `QvcAttempts` / `FlightDetails::MobilizeService` for those stages), with `expected_current_stage_code` set to the
  stage the staff member picked. So prerequisites, outcome gates (unfit holds),
  evidence validation, history, audit, the stage SMS/push/robocall, the fee
  voucher after "fit", and auto-moves all behave exactly as they do today.
- **One transaction per candidate.** A failure skips that candidate and the rest
  carry on. Each result is recorded as moved, or skipped with the reason
  (`stage_changed`, `medical_fit_required`, `payment_required`, ...).
- **Background job with progress**, like the document ZIP downloads. New tables
  `bulk_stage_update_batches` (actor, from stage, to stage, shared evidence,
  note, status, counts, request id) and `bulk_stage_update_items`
  (candidate assignment, status, reason, history entry). Unique
  (batch, assignment). The job is idempotent: done items are skipped on retry.
- **Cap** of 100 candidates per batch, the same as one page of the list. The
  backend refuses a batch of more than 100.
- **Scope.** Candidates are filtered through `Access::DataScope`, so a person
  only sees and moves candidates in their countries or campaigns.
- **Concurrency.** Each item locks its assignment, as the single services
  already do. A candidate someone moved by hand in the meantime is skipped as
  `stage_changed`.

### Endpoints (staff namespace, `/api/v1`)

| Method | Path | Purpose |
|---|---|---|
| GET | `bulk_stage_updates/candidates?stage_code=&to_stage_code=&campaign_id=&craft_id=&q=&page=` | Candidates at that stage, ordered by name, 100 per page, movable ones first, each with `allowed` + `blocking_reasons`; totals of movable and held candidates; counts per next stage for the group picker |
| GET | `bulk_stage_updates/form?to_stage_code=` | Fields and defaults for the next stage (reuses `StageRequirements.fields_for` + settings defaults) |
| POST | `bulk_stage_updates/preview` | What the confirm popup shows (section 5): how many will move and how many will be skipped, the values set for all, the stages they end up in, and for Fit the voucher amount. Changes nothing |
| POST | `bulk_stage_updates` | Start a batch: `from_stage_code`, `to_stage_code`, `candidate_ids[]`, `evidence`, `note`; `Idempotency-Key` required; 202 |
| GET | `bulk_stage_updates` | History |
| GET | `bulk_stage_updates/:id` | Progress and per-candidate results |

OpenAPI, request specs, service and job specs, N+1 checks on the list endpoint.

## 3. Permissions

- New access module **`bulk_stage_updates`**, levels `read` / `write`,
  **no tier defaults**, so only developers hold it (developers get every
  module's top level). It then appears on the Roles and Team access pages like
  the rest, and a developer can give it to Super User / Admin / Executive or a
  single person without a deploy.
- Codes in `Access::PermissionMap`:
  - `view_bulk_stage_updates` → `bulk_stage_updates read` (page + history)
  - `bulk_update_workflow_stage` → `bulk_stage_updates write` (run a batch)
- Running a batch also needs `manage_workflow` (Workflow status write). Someone
  who cannot move one candidate should not move a hundred. The per-candidate
  services already check it.
- A migration inserts the module after `workflow_status` (same pattern as
  `SplitContactSmsAndBackupsAccessModules`), with no role or user rows. Names in
  `en.yml` / `ur.yml`. A Pundit policy for the new controller.

## 4. Admin web page — "Bulk stage update"

1. Under the workflow menu, shown only with `view_bulk_stage_updates`.
2. **Filters:** **Stage** (current stage; only stages whose next stage is
   bulk-eligible) and **Craft**, so staff can move one craft only. The page
   also follows the campaign picked at the top of the admin app, like the
   other pages, and has a name/CNIC search box to find someone quickly to
   untick.
3. Because the next stage depends on the process (KSA, Qatar, standard), the
   list is grouped by next stage, e.g. "Medical Appointment → Medical Result
   (230 candidates)". Pick one group.
4. **The list shows every filtered candidate, 100 per page.** On the page you
   are on, every candidate who can move is **ticked by default**. Buttons at
   the top: **Select all** and **Unselect all** (for this page). Staff untick
   anyone they want to leave out.
5. **Selection is per page only; it does not carry across pages.** One move
   takes the ticked candidates of the current page, so at most 100.
6. Candidates who move leave this stage, so they drop out of the filter. The
   list reloads and the next 100 come up on page 1 by themselves. Staff repeat
   until done. Anyone they unticked stays unticked while the page is open, so
   they don't have to untick them again after each reload.
7. **Columns:** Name (links to the candidate's page), CNIC, Mobile, Current
   stage, Passport, File number, Onboarding fee (the amount this candidate
   pays: their own fee if it was changed, otherwise the default). Full
   numbers, no masking, as on the other admin pages. **Ordered by name.**
8. Candidates who can't move yet (e.g. visa rejected, flight not yet departed)
   come after the movable ones, greyed, with the reason, and can't be ticked.
   The header shows both numbers: "230 at this stage · 224 can move · 6 held".
9. One form for the next stage, filled with its defaults (see below). Anything
   changed here applies to every ticked candidate. Candidates who need a
   different value (another centre or date, or Unfit instead of Fit) are
   unticked and done in a separate batch.
10. **Move selected candidates (98)** opens the confirm popup (section 5).
11. After confirming: a progress bar, then the result: "98 candidates moved to
    Medical Result. 98 vouchers created and texted." Anyone skipped is listed
    with the reason. Every batch is kept in the history list.

### Form defaults per stage

| Next stage | Filled in with | Staff can change before confirming |
|---|---|---|
| Medical appointment | centre, address, date, time from Medical appointment settings | yes |
| Medical result | outcome **Fit**, result date **today** | outcome (Fit/Unfit) and date |
| QVC appointment | centre, address, time from QVC appointment settings; date empty | yes |
| QVC outcome | none, staff pick approved / re-medical / rejected | — |
| Biometric, protection, appeared, ticket handover, mobilized | date **today** | yes |
| E-number requested, stamping case prepared/sent | nothing to enter | — |

## 5. Confirm popup

Before anything moves, the popup shows everything that will happen. Its
content comes from the preview endpoint, so it matches what the job will do.

1. **Who:** the count only, no list of names (the list is already on the
   page): "All selected candidates (98) will be moved from Medical Appointment
   to Medical Result."
2. **What is set for all of them:** the form values, e.g. "Centre: Al-Shifa
   GAMCA Centre, Lahore · Date: 15 Dec 2026 · Time: 09:00. This centre, date
   and time is set for all 98 candidates. To give anyone a different centre or
   date, cancel, untick them, and move them separately."
3. **What happens next:** written for the stage being entered:
   - Every move: "Each candidate gets the stage SMS and app notification"
     (and the call, where that stage has a robocall recording).
   - **Medical result, Fit:** "These candidates are marked medically fit on
     11 Dec 2026 and move on to Mobilization Fee. A payment voucher is created
     for each of them and its code is sent by SMS." Then the amount: "Voucher
     amount: Rs 26,860 (fee Rs 26,800 + KuickPay charge Rs 60)". Candidates
     whose fee was changed on their own page are listed separately with their
     own amount: "3 candidates have their own fee: Ahmed Khan Rs 20,060, ...".
   - **Medical result, Unfit:** "These candidates are marked medically unfit
     and stay at Medical Result. No voucher is created." The outcome is shown
     large and in a warning colour so a wrong choice stands out.
   - **QVC outcome rejected / re-medical:** they stay at the QVC stage.
   - Any further automatic move is named, e.g. "then move on to E-Number
     Processing".
4. **Buttons:** Cancel and "Move 98 candidates". If some ticked candidates
   can no longer move when the popup opens (someone moved them by hand), it
   says so as a count: "2 of them will be skipped: already moved."

## 6. Ticket split

1. BE: access module, permission codes, migration, locales, policy.
2. BE: eligible-stage registry, candidates/form/preview endpoints, batch
   tables, job, create/show/index endpoints, OpenAPI, specs.
3. FE: page, nav gating, picker, form with defaults, confirm popup, progress,
   results, history, tests.

## 7. Decided (user, 2026-12-11)

- Medical result: one outcome (Fit or Unfit) for the whole batch, result date
  today by default and changeable.
- Mobilized is included.
- The list shows all filtered candidates, 100 per page, all ticked by default,
  with Select all / Unselect all. Selection is per page; one move is at most
  the 100 on the page. Moved candidates leave the filter, so the next 100 come
  up on page 1.
- Filters: stage and craft (plus the campaign picked at the top and a
  name/CNIC search). Columns: name, CNIC, mobile, current stage, passport,
  file number, onboarding fee. Ordered by name.
- The confirm popup shows the count ("All selected candidates (N) will be
  moved"), not the names, plus the values set for all of them and what
  happens after (voucher, its amount, SMS).

## 8. Open questions

1. **Re-decisions** (a new result after Unfit, a QVC re-medical) stay on the
   candidate page, since bulk only moves forward. OK?

## 9. Built (backend, 2026-12-11)

- Permission: access module `bulk_stage_updates` (read/write), codes
  `view_bulk_stage_updates` and `bulk_update_workflow_stage`, migration
  `AddBulkStageUpdatesAccessModule` (developer role only, at write).
- Tables `bulk_stage_updates` and `bulk_stage_update_items` (migration
  `CreateBulkStageUpdates`); statuses queued, running, completed.
- `GET /api/v1/admin/bulk_stage_updates/candidates`: the stage picker
  (`meta.from_stages`), counts per next stage (`meta.next_stages`), then a page
  of 100 with totals and the form (`meta.form.fields`, with defaults).
- `POST /api/v1/admin/bulk_stage_updates/preview`: the confirm popup's summary.
- `POST /api/v1/admin/bulk_stage_updates` (Idempotency-Key, 202), then
  `GET .../bulk_stage_updates/{id}` for progress and each candidate's result, and
  `GET .../bulk_stage_updates` for the history.
- Code: `Admin::BulkStageUpdates::{Stages, CandidateQuery, Choice, PreviewService,
  CreateService, RunService, CandidateMove, FromStages}` and `RunJob`.
- Skipped candidates carry the error code their move raised (e.g.
  `workflow_transition_stale`), or `unexpected_error` (reported to error
  tracking). Held candidates in the list carry `visa_issued_required`,
  `medical_fit_required` or `flight_not_departed`.
