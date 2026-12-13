# Two-step document approval

Agreed 2026-12-12. Runs only while the developer-only App Settings switch `document_approval_enabled`
is on; off (the default), verify stays the final decision of anyone who manages documents.

## Who does what

| | Documents write (Executive) | Also Document approval write (Business Unit Admin, Super User) |
|---|---|---|
| Mark a document ready for approval | Yes | Yes |
| Reject with a reason | Yes | Yes |
| Approve | No | Yes, whether or not it was marked ready |
| Bank details | Sees them in full with the proof; marks ready or rejects | Approves or rejects, without any other payments access |
| Approve N candidates | No | Super User at first: needs Bulk document approval write (can be handed to Business Unit Admins) and Workflow status write |

An approver may approve a document they marked ready themselves, or one nobody did: the client chose speed
over a strict two-person rule. The audit log shows who did each step.

## How it works

- `candidate_documents.checked_at` / `checked_by_id` record who marked a document ready. Its status stays
  `under_verification` (API `pending_review`) until the final decision, so the candidate app, the workflow
  prerequisites, reports and ZIP downloads are unchanged.
- `candidate_bank_details.checked_at` / `checked_by_id` do the same for the bank details. Marking them ready means
  comparing the account number with the proof, so Executives see both in full while the switch is on; each full
  view is audited. Details the candidate changes afterwards are a new row and need marking again.
- A candidate is **ready for approval** (`Admin::DocumentApprovals::ReadyQuery`) when every required document
  they submitted is marked ready or approved, none is rejected or being uploaded again, their bank details, if
  submitted, are marked ready too, and a document or the bank details still wait for the approver. Judged over all their current documents, because a document
  uploaded again after a rejection comes in a submission of its own.
- **Approve N candidates** approves up to 500 candidates in the background, longest waiting first. Each one goes
  through the same decision services as a single approval, then moves from Documents Verified to their
  country's medical appointment stage. A KSA candidate with an approved GAMCA report passes the medical, as
  before. Candidates already past the document stages stay where they are.
- Skipped, with nothing approved: bank details missing or rejected, an expired police certificate, or no
  longer ready.
- Approving one candidate or one document stops at Documents Verified, as before.

## Endpoints

- `POST /admin/candidate_documents/:id/checks`: mark ready.
- `POST /admin/candidates/:id/bank_details/check`: mark the bank details ready.
- `GET /admin/document_approvals/candidates`: the ready list; its total is the tab's number.
- `POST /admin/document_approvals/preview`, `POST /admin/document_approvals`, `GET /admin/document_approvals/:id`.
- `GET /admin/document_submissions?filter[status]=awaiting_check`: documents or bank details nobody has marked
  ready yet.

## Release

1. Deploy the backend (migrations `AddDocumentApproval`, `CreateDocumentApprovalBatches`,
   `SplitTrainingVideosAccessModule`, `AddChecksToCandidateBankDetails`), then the web app.
2. At once, whatever the switch: creating campaigns needs Campaigns write and importing needs Candidate import
   write, so Executives lose both by default.
3. Turn on Document approval in App Settings once the team knows the new steps.
