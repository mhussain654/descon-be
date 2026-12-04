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

- A file never shows more than its page does: the payments file keeps the CNIC masked, and the bulk
  call and bulk SMS files keep the mobile number masked. Only the candidate export has full CNIC,
  mobile and passport numbers.
- The audit entry records who downloaded, how many rows and which filters were used, never the
  filter values (a search can be a CNIC or a mobile number).
- Files are UTF-8 with a byte order mark (Urdu names), text cells that a spreadsheet would run as a
  formula are neutralized, headers and values follow the staff member's language, and times are in
  Pakistan time.
