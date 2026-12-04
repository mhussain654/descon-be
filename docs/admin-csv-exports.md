# Admin CSV exports

Staff can download these admin lists as CSV. Each download holds every record the page's current
search, filters, sort and working campaign match (not just the visible page), and needs the same
permission as the page itself.

| Page | Endpoint | Permission | Audit action |
| --- | --- | --- | --- |
| Candidates | `GET /api/v1/admin/candidates/export` | view or manage candidates | `candidates_exported` |
| Mobilization | `GET /api/v1/admin/mobilizations/export` | view or manage candidates | `mobilizations_exported` |
| Document reviews | `GET /api/v1/admin/document_submissions/export` | manage candidate documents | `document_reviews_exported` |
| Finance payments | `GET /api/v1/admin/payments/export` | view or manage payments | `payments_exported` |
| Bulk call | `GET /api/v1/admin/bulk_calls/export` | trigger AI calls | `bulk_call_candidates_exported` |
| Bulk SMS | `GET /api/v1/admin/bulk_sms/export` | send bulk SMS | `bulk_sms_candidates_exported` |
| Authentication (Candidates) | `GET /api/v1/admin/authentication_logs/candidates/export` | developer only | `candidate_sign_ins_exported` |

- Nothing is masked in the admin dashboard (decided 2026-12-04): pages and files show the full
  CNIC, mobile number and passport number. Mobile numbers are written as `0300-1234567`, which Excel
  keeps as text.
- The audit entry records who downloaded, how many rows and which filters were used, never the
  filter values (a search can be a CNIC or a mobile number).
- Files are UTF-8 with a byte order mark (Urdu names), text cells that a spreadsheet would run as a
  formula are neutralized, headers and values follow the staff member's language, and times are in
  Pakistan time.

The Authentication file holds name, mobile number, CNIC, last sign-in, last used app, sign-ins and
OTPs sent. Its page filters by:

- **Signed in:** signed in now (active account with a live session), signed out (has signed in
  before, but is not signed in now: signed out, session expired or ended, or account deactivated),
  or never signed in. A phone that signed out with no internet, or removed the app, counts as
  signed in until its session expires (30 days after it was last used).
- **Last used app:** a from/to day range in Pakistan time.
