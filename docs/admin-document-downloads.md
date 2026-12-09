# Download documents

Staff can download many candidates' documents as one ZIP, to share them outside
the system, from **Download documents** in the admin menu. Each candidate's page
also has **Download all documents** in its Documents tab.

## Who can use it

The `download_candidate_documents` permission, developer-only by default (deleting a ready ZIP needs `delete_candidate_document_zips` as well; see below). A
developer can give it to another role (Admin, HR...) on the Roles screen. A ZIP
holds passports and CNICs, so every ZIP asked for and every download is in the
audit log (`candidate_documents_download_requested`,
`candidate_documents_download_retried`, `candidate_documents_download_deleted`, `candidate_documents_download_accessed`, `candidate_documents_archive_downloaded`),
with the filter names used but never their values.

## The page

Two tabs, so asking for a ZIP and downloading a ready one are separate steps:

- **Prepare download**: the filters, the candidate list and three buttons,
  each named for what it does -- **Prepare ZIP – all documents**,
  **Prepare ZIP – verified documents only**, **Prepare ZIP – include all
  candidates and empty folders** -- because pressing one only asks for a ZIP; it
  is built in the background. The page then says "Your ZIP is being prepared.
  You can leave this page and return later." and opens Downloads.
- **Downloads**: the requests of the selected campaign, newest first. Each ZIP
  is **Queued**, **Preparing** (with how many candidates are done, as the
  server counts them -- no percentage is invented), **Ready** (with
  **Download ZIP** and until when), **Failed** (**Retry**), **Expired** or
  **Deleted** (**Prepare again**). The parts of one request stay together as "Part 1 of 2".

The tab shows "Downloads (2 ready)" and the Prepare tab a line "2 ZIP files are
ready" with **View downloads**, so a finished ZIP is never lost. Both tabs stay
open in the background, so ticks and filters survive a visit to the other.

**Delete** is a permission of its own, `delete_candidate_document_zips`
(developer-only by default, like the first; a developer can give it to another
role on the Roles screen), because deleting is permanent. It works on top of
the page's permission, so a role needs both. Staff without it see no Delete
button.

**Delete** (on a ready ZIP, after a confirmation) removes the file from storage
at once (`DELETE /api/v1/admin/document_downloads/{id}`), so a staff member who
has downloaded it need not leave gigabytes on the disk for two days; a request
of 300 candidates with documents is easily 5-6 GB. The permanent deletion is
audited, the row stays as history with the status **Deleted**, and the ZIP can
be prepared again. Only a ready ZIP can be deleted; the other files go by
themselves after two days.

**Retry** and **Prepare again** ask again for the same candidates and documents
(`POST /api/v1/admin/document_downloads/{id}/retry`): a new single ZIP is queued
(a failed part 2 of 2 comes back as its own ZIP of those candidates) and the old
row stays as history. Only a failed, expired or deleted ZIP can be asked for again.

## Choosing candidates

The page follows the selected campaign, like every candidate list (All campaigns
leaves out the Test campaign). Filters: search (name, CNIC, file number...),
country (shown only under All campaigns, as a campaign has one country), craft,
workflow stage, and documents:

| Documents | Candidates |
| --- | --- |
| Has documents | a file a ZIP would hold (submitted, not rejected) |
| No documents | nothing a ZIP would hold |
| Pending | a submitted document waits for review |
| Verified | something verified, nothing waiting or rejected |

Staff tick candidates (always within the filtered list) or take everyone the
filters match, then press one of three buttons -- one button per kind of ZIP,
so no option changes what another button does:

| Button | API (`document_set`, `candidate_set`) | In the ZIP |
| --- | --- | --- |
| Prepare ZIP – all documents | `all`, `with_documents` | candidates with a submitted document, all of them |
| Prepare ZIP – verified documents only | `verified`, `with_documents` | candidates with a verified document, verified ones only |
| Prepare ZIP – include all candidates and empty folders | `all`, `everyone` | everyone; an empty folder shows who has nothing yet |

The Documents filter decides which buttons the page shows, so none is there
only to be useless:

| Documents filter | Buttons shown |
| --- | --- |
| Any | all three |
| Has documents | all documents, verified only (everyone listed has files, so no empty folders) |
| Verified | all documents (a verified-only ZIP would be the same) |
| Pending | all documents |
| No documents | none: the page says there is nothing to download yet |

A button is off when its set holds no file: a ZIP of empty folders only is no
use. The API also accepts `verified` with `everyone`; the page does not offer it.

A ZIP holds at most 200 candidates (`MAX_CANDIDATES`). A longer list is split
automatically, in the list's order, into parts of 200 -- one ZIP each, e.g.
`candidate-documents-2026-12-08-part-1-of-2.zip` -- so nobody is missed or
repeated, as could happen with hand-typed ranges if the list changed between
them. At most 10 parts (`MAX_PARTS`, 2,000 candidates) per request; each part
builds and shows in the history on its own. The parts of one request share a
`group_id`: the history lists them together under a heading of their own --
when, who, which documents, how many candidates and files, and "1 of 2 ready"
-- with part 1 first, shaded alike with a coloured bar down the start and
labelled "Part 1 of 2" where a single ZIP shows its date. On a phone the heading
and its parts are drawn as one card with the same coloured bar, and each ready
part has **Download ZIP** and **Delete** side by side at equal width; on a wide
screen the two buttons share one line, and below that they stack at equal
width. Once every part is ready the heading offers **Download
all 2 files**, which starts each file's download in turn through its own
five-minute link (the browser may ask once to allow multiple downloads). The
ZIPs cannot be merged: one ZIP holds at most 200 candidates.

Before starting, the page shows the number of candidates, the size and how
long the ZIP should take. The time comes from what goes in the ZIP, not from
the number of candidates: half a second per file plus the size at 2 MB a
second (`CandidateDocumentDownload::ESTIMATED_SECONDS_PER_FILE` and
`ESTIMATED_BYTES_PER_SECOND`, sent to the page as `limits`). A typical
candidate, 10 files of 2 MB, comes to about 15 seconds; a candidate with no
documents adds nothing. The time shown is for all documents, the larger set.

**All documents** means every submitted document that is not rejected
(waiting for review or verified). Rejected documents and documents not yet
submitted are never included.

## The ZIP

`Admin::DocumentDownloads::BuildArchiveJob` builds it in the background and
counts candidates done, so the page shows progress. One folder per candidate:
`Name_CNIC_FileNumber` (the client's choice), or `Name_CNIC` while no file
number is set, e.g. `Ahmed Khan_35202-1234567-1_500123/Passport - page 1.jpg`.

The file is `candidate-documents-2026-12-08.zip`. When a craft was filtered on,
its name goes before the date -- `candidate-documents-Fitter-Mech-2026-12-08.zip`
-- as named when the ZIP was asked for (`craft_name`). Ticked candidates are
sent with the page's filters, so ticking within a craft names the file too.

A ready ZIP is kept for two days (`KEPT_FOR`) unless staff delete it sooner; the page says until when. The
hourly `Admin::DocumentDownloads::PurgeExpiredJob` deletes it and marks it
expired, and marks failed any build still unfinished after six hours. The row
stays as history: who, when, which filters, how many candidates, which part,
status.

## Downloading

**Download** asks for a link each time
(`POST /api/v1/admin/document_downloads/{id}/access`). The link works for five
minutes only, so a copied link soon stops working.

The candidate page's button builds that candidate's ZIP at once
(`GET /api/v1/admin/candidates/{id}/document_archive`) and keeps nothing.
