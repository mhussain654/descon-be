# Staff access control: hierarchy, delegation and data scope

Plan for Trello ticket 6, "User hierarchy, Authority & Access Control Matrix".
The client's matrix (46 functions, 3 tiers) and org chart are the starting point,
adjusted to standard multi-level practice. Status: agreed direction, 2026-12-09.

## Goals

1. Tiers: **Developer > Super User > Admin > Executive**.
2. Each user has, per module, a level: **none, read, write, delete, manage**.
3. Each user has a **scope**: all countries, assigned countries, or assigned campaigns.
   A business unit is a destination `Country`; a campaign is a `Campaign`.
4. Each level hands out access to the levels below it from a **Team access** page.
5. **Everything is data, not code.** A developer can change any tier, default,
   per-user level, scope or rule from the admin, without a deploy, when the
   client or company asks.

## What stays fixed in code, and what a developer can change

| Fixed in code | Editable by a developer (stored in the database) |
|---|---|
| The five levels and their order (none < read < write < delete < manage) | Tiers: name, rank, scope kind, active. New tiers can be added between existing ones |
| What each module *means* (which actions check which module) | Modules: display name, order, which levels apply, active |
| Data scoping rules (how a scope narrows a query) | Each tier's default level per module |
| | Any user's tier, levels, scope kind and scope (countries, campaigns) |
| | Rules: maker-checker, cascade removal, minimum Super Users, outsourced masking, who sees unassigned candidates, MFA per tier |

A brand-new module still needs code (something has to check it). Everything else
is a setting.

## Data model

Extend what exists rather than replace it.

- **`roles`** (exists) becomes the tier table. Add:
  - `rank` integer (developer 100, super_user 80, admin 60, executive 40; gaps leave room).
  - `scope_kind`: `all`, `countries`, `campaigns`.
  - `name_en`.
- **`access_modules`** (new): `code`, `name_en`, `position`, `allowed_levels` (array),
  `active`, `system_defined`.
- **`role_module_levels`** (new): `role_id`, `access_module_id`, `level`. The tier defaults.
  Replaces `role_permissions`.
- **`user_module_levels`** (new): `user_id`, `access_module_id`, `level`,
  `granted_by_id`. A per-user setting that replaces the tier default for that
  module. Level `none` removes access.
- **`users`**: add `scope_kind` (nullable; overrides the tier's) and `outsourced` boolean.
- **`user_country_scopes`** (new): `user_id`, `country_id`, `granted_by_id`.
- **`user_campaign_scopes`** (new): `user_id`, `campaign_id`, `granted_by_id`.
- **`AccessControlSetting.current`** (new, single row, like `SupportSetting`): the rules.
  - `maker_checker_documents` (bool)
  - `cascade_removal` (bool)
  - `min_active_super_users` (int, 2)
  - `mask_identity_for_outsourced` (bool)
  - `unassigned_candidates_visible_to` (tier code)
  - `mfa_required_from_rank` (int, later)

Effective level for a module = the user's own setting if there is one, else the tier default.

## Resolver

`Access::Resolver.new(user)` is built once per request and memoised. It holds:
- `level(:documents)` gives `:write`, and `at_least?(:documents, :write)`.
- `scope_kind`, `country_ids` and `campaign_ids`.
- `in_scope?(candidate)`, judged by the candidate's **current** assignment (campaign
  for `campaigns`, country for `countries`).

The resolver replaces today's `User#permission?`, which queries the database on every call.
The profile serializer sends `modules: { documents: "write", ... }` and the scope to the web app.

## Enforcement

- **`ApplicationPolicy`** gains `level_at_least?(module, level)` and `in_scope?(record)`.
- **Transition:** a mapping from each of the 42 current permission codes to a module and level
  keeps `permission_granted?(code)` working. The 39 policies can then move to modules one by one,
  with nothing broken in between. Once none use codes, `permissions` and
  `role_permissions` are dropped.
- **Every `Scope#resolve`** goes through `Access::DataScope`, which narrows by country or
  campaign. This covers candidate-level and assignment-level records (payments,
  documents, communications, calls), plus records that name a campaign directly
  (imports, ZIP downloads, announcements).
- **Single-record actions** (show, update, verify, download) check `in_scope?` too.
  Without that check, anyone can open a record outside their scope by changing an ID in the URL.
- **Campaign picker:** `Admin::CampaignSelection` stays as a filter, but now inside the user's
  scope. The campaign list returns only campaigns the user can access. "All campaigns"
  means all of *theirs*.
- **Dashboards, reports, CSV exports and ZIP downloads** all go through the same data scope.
  Report exports start being audited.

## Delegation rules (enforced in one service, `Access::GrantService`)

1. You can only change people with a **lower rank** than you, never yourself.
2. You can only grant a level **you hold yourself**, and only modules where you have **manage**.
3. Scope can only be granted **inside your own scope**.
4. When `cascade_removal` is on, lowering someone also lowers what they granted to others,
   down to their new level.
5. **Developers are exempt from rules 1–4.** They can set anything for anyone,
   except their own account and other developer accounts.
6. Guards:
   - At least `min_active_super_users` Super Users stay active.
   - Developer accounts are hidden from everyone who isn't a developer.
7. Every change is audited:
   - `staff_access_level_changed`
   - `staff_scope_granted` / `staff_scope_removed`
   - `role_default_level_changed`
   - `access_rule_changed`
   
   Each entry records the old and new values and who made the change.

Levels are read on every request, so a change applies within one request. Changing someone's
tier still signs them out of every session, as it does today.

## Default levels per tier

M = manage, D = delete, W = write, R = read, — = none. Developer has M on everything.

| Module | Super | Admin | Executive |
|---|---|---|---|
| dashboard | M | R | R |
| campaigns | M | W | R |
| staff_users | M | R | — |
| staff_passwords | — | — | — |
| team_assignments | M | W | — |
| candidates | M | W | W |
| candidate_import | M | W | — |
| identity_fields | M | W | R |
| workflow_status | M | W | W |
| bulk_stage_updates | — | — | — |
| workflow_corrections | M | — | — |
| documents | M | W | W |
| document_approval | M | W | — |
| bulk_document_approval | W | — | — |
| bulk_downloads | M | W | — |
| payments | M | R | — |
| calls_and_sms | — | — | — |
| bulk_communications | M | W | — |
| contact_sms | — | W | — |
| global_announcements | — | — | — |
| communication_history | M | W | W |
| reports | M | R | R |
| audit_log | — | R | — |
| settings | M | — | — |
| training_videos | M | — | — |
| reference_data | — | — | — |
| system_logs | — | — | — |
| backups | R | — | — |

The levels each module allows:
- audit_log: read only.
- communication_history: up to write. Nobody deletes history.
- bulk_stage_updates: read (the page and its history) and write (run a batch). Developer-only
  at first (docs/bulk-stage-update-plan.md); migration `AddBulkStageUpdatesAccessModule`.
- staff_passwords: write (set a new password for somebody else; also takes staff_users at
  write). Developer-only at first; migration `AddStaffPasswordsAccessModule`.
- bulk_document_approval: write only ("Approve N candidates", which also takes document_approval and
  workflow_status at write). Super User and developer at first; migration `AddBulkDocumentApprovalAccessModule`.
- training_videos: write (edit a video's title, description and order) and manage (also upload, publish,
  delete). Split from settings by migration `SplitTrainingVideosAccessModule`; everyone keeps what they had.
- Delete means archive everywhere. There are no hard deletes.

Moving existing roles to tiers:

| Current role | New tier | Change to defaults |
|---|---|---|
| admin | super_user | None |
| mps | admin | None |
| hr | executive | None |
| finance | executive | payments W, the rest R |
| management | admin | Every module R |

Country and campaign scopes for moved users start **empty except for Super Users**. A Super
User assigns them before the release goes live (see the release checklist).

## Tickets (one at a time, per AGENTS.md)

1. **Access data model and resolver.** Done on `feature/access-control-foundation`. No behaviour change.
   - Tables: `access_modules`, `role_module_levels`, `user_module_levels`,
     `user_country_scopes`, `user_campaign_scopes`, plus `scope_kind` on roles and users.
   - The 22 modules, and each existing role's starting levels from the grid
     (`Access::RoleDefaults`), are loaded by migration and seeds.
   - `Access::EffectiveAccess` works out a user's levels and scope. Nothing calls it for
     authorization yet.
   - Left out on purpose: renaming roles to tiers, and the code-to-module mapping. The web
     app hard-codes the six role codes (its login client rejects unknown roles), so those
     move to the switch-over ticket below, done in backend and web together.
   - `AccessControlSetting` and the `outsourced` flag arrive with the tickets that use them
     (2, 3, 6, 7), not before.
1b. **Switch-over** (backend and web together). Done on `feature/access-control-foundation`
    (backend) and `feature/staff-tier-roles` (web).
   - Tiers `developer` (100), `super_user` (80), `business_unit_admin` (60), `executive` (40)
     in `roles.rank`. Migration `MoveStaffToTierRoles`: admin → super_user, mps and management →
     business_unit_admin, hr and finance → executive. Each tier starts with its main old role's
     levels; finance and management keep their differences as per-person levels. Every move is
     audited (`staff_tier_migration`) and signs the person out. Old roles are switched off, kept
     for `down`.
   - `User#permission?` answers through module levels via `Access::PermissionMap` (code →
     module and level). The profile still sends permission codes, so web screens keep working.
   - New `developer_tools` module (manage only, developer by default) for the technical switches:
     App Settings, call limits, bulk and automatic call settings, staff-sent sign-in codes.
   - The role-permissions screen and endpoint are gone (nothing reads `role_permissions` now).
     Access is edited in tickets 3 and 4.
   - The web app knows the new role codes and labels (English and Urdu).
   - **What changes for people, by the grid** (tell the client before release):
     - Super Users (old admins) gain what was developer-only: reference data, audit log, job and
       sign-in logs, settings (call scripts, training, support, notification settings), global
       app notifications, bulk and contact SMS, ZIP downloads and deleting them, uploaded-document
       view, workflow corrections, CNIC edits, marking a fee paid by hand, backups.
     - Business Unit Admins (old MPS) gain candidate create/edit and import, CNIC edits, bulk
       and contact SMS, ZIP downloads, staff list read and audit log read; old management staff
       stay read-only.
     - Executives (old HR) lose AI calls and candidate SMS, and gain moving candidates through
       the workflow. Finance staff keep payments.
   - Until ticket 2, nothing was narrowed to a person's countries or campaigns. Ticket 2 adds
     that; release 1b and 2 together.
   - `candidate_import`, `campaigns` and `document_approval` had no codes mapped until
     `AddDocumentApproval` (2026-12-12): campaigns write creates campaigns, candidate_import read
     sees and write runs imports, document_approval write approves documents.
   - Document verify/reject follows `documents` write, so Executives can still make the final
     document decision until the `document_approval` switch is on (ticket 6).
2. **Data scoping.** Done on `feature/access-control-foundation` (backend) and
   `feature/staff-tier-roles` (web).
   - `Access::DataScope`: a staff member whose scope kind is not `all` sees only candidates
     whose current assignment is in their countries (`countries`) or campaigns (`campaigns`),
     and the records that belong to those candidates. A candidate with no assignment yet is
     seen only by staff who cover all countries.
   - Switch: `access_scoping_enabled` on the App Settings row (developer-only page, off by
     default), not a separate `AccessControlSetting`: it is one on/off flag and App Settings
     already holds the developer switches. Turn it on once everyone's countries and campaigns
     are entered; turning it off undoes the narrowing at once, without a deploy.
   - Where it applies:
     - Policy scopes: candidates and workflow, payments, bank details, document submissions and
       documents, communications, AI calls, audit events (events about no candidate are left
       out), candidate sign-in logs, campaigns, ZIP downloads (covered campaign or own), bulk SMS
       and call batches (own only).
     - `Admin::CampaignSelection` (every list, dashboard, report and export already goes through
       it) adds the scope on top of the working campaign.
     - Lookups by id that no policy scope covered (document review and access, bank details,
       payment detail and corrections, profile photo review) go through it too, so an id
       outside the scope returns 404, as if it did not exist.
     - Writes: the campaign on candidate create, edit and import, the working campaign on the
       profile, and the country of a new campaign must be covered; otherwise "unknown campaign"
       or "unknown country". Narrowed staff cannot use the Test campaign.
   - Report exports are now audited (`report_exported`); the other exports already were.
   - Specs: `spec/models/access/data_scope_spec.rb`, `spec/requests/api/v1/admin/data_scoping_spec.rb`.
   - Not narrowed: staff-account screens (ticket 3 decides who sees whom), reference data and
     settings (not candidate data).
3. **Team access page** (API and web). Done on `feature/access-control-foundation` (backend)
   and `feature/staff-tier-roles` (web).
   - `GET /admin/team_members`, `GET` and `PATCH /admin/team_members/:id/access`.
   - Who: `view_team_access` (team assignments read) to look, `manage_team_access` (team
     assignments write) to change. By default Super Users and Business Unit Admins.
   - `Access::Delegation` holds rules 1–3 and 5: people ranked below you only (developers:
     everyone but developers), levels only on modules you manage, countries and campaigns only
     inside your own scope. A Business Unit Admin sees the people below who share one of their
     countries (or a campaign in one), or who cover nothing yet.
   - `Access::GrantService` applies a change all or nothing and audits each level and each
     country or campaign given or taken away.
   - By default a Business Unit Admin has team assignments write but manages no module, so
     they assign campaigns to Executives in their countries but don't change levels. Super
     Users change levels on every module they manage (not the audit log or system logs, which
     they only read).
   - Cascade removal, the minimum number of Super Users and changing someone's scope kind came
     with ticket 4.
4. **Developer access control page.** Done on `feature/access-control-foundation` (backend) and
   `feature/staff-tier-roles` (web).
   - `GET /admin/access_control` (tiers, modules, defaults, rules in one read);
     `POST /admin/staff_tiers`, `PATCH /admin/staff_tiers/:code`,
     `PATCH /admin/staff_tiers/:code/default_levels`, `PATCH /admin/access_modules/:code`,
     `PATCH /admin/access_control_setting`. Every write answers with the whole page.
   - Who: developer accounts only (`manage_access_control`, developer tools manage, **and** the
     developer tier). Handing developer tools to a Super User does not open this page: these
     settings decide everyone's access, the Super User tier's own included.
   - Tiers (`Access::TierService`): English and Urdu names (`roles.name_en` / `name_ur`, which win
     over the built-in translation), rank 1–99 and unique among active tiers (partial unique
     index), scope kind, in use. The developer tier is fixed. A tier still held by active or
     invited staff cannot be switched off. A new tier starts with no access.
   - Tier defaults (`Access::TierDefaultsService`): the grid; the developer column stays at manage.
   - Modules (`Access::ModuleSettingsService`): levels offered and in use. Developer tools stays on
     at manage. Levels on a switched-off module are kept for when it is switched back on.
   - Rules: `AccessControlSetting` (single row) with `cascade_removal` (default on) and
     `min_active_super_users` (default 1, 1–20). The old "last active Super User" check now uses
     the minimum (`Users::SuperUserMinimum`).
   - Cascade removal (`Access::CascadeRemoval`, rule 4): when someone's level drops — a Team access
     change, a tier change on the Users page, a lowered tier default, or a level taken off a
     module — what they handed on drops to their new level, on down the chain. Each lowered level
     is audited as `staff_access_level_changed` with reason `cascade_removal`. Levels only:
     countries and campaigns a person gave are not taken back.
   - Developers change a person's scope kind on the Team access page (`staff_scope_kind_changed`).
   - `GET /admin/staff_roles`: the tiers the caller may give, so the Users page offers tiers a
     developer added, by their own names.
   - Audited: `staff_tier_created`, `staff_tier_changed`, `role_default_level_changed`,
     `access_module_changed`, `access_rule_changed`.
5. **Move policies and web checks to modules.**
   - `hasPermission(code)` becomes `can(module, level)` in the web app (menu, route guard,
     components).
   - Drop `permissions` and `role_permissions`. Update OpenAPI.
6. **Document approval**, behind the App Settings switch `document_approval_enabled` (off by default).
   See docs/document-approval-plan.md. Agreed 2026-12-12: Admins and Super Users may approve a document
   directly, without an Executive marking it ready first.
7. **Communications split and outsourced staff.**
   - Separate global announcements from campaign notifications.
   - `outsourced` flag, with identity masking for outsourced staff when the rule is on.
8. **Later, as separate tickets:**
   - Archive and restore campaigns and candidates.
   - Unlock request for approved records (Admin asks, Super User approves).
   - Per-country audit view for Admins.
   - Staff MFA.

## Release checklist

- Tell the client what each moved user can now do. Get country assignments for each Admin
  and campaign assignments for each Executive, then enter them before switching scoping on.
- Ticket 2 ships switched off (`access_scoping_enabled` in App Settings). Enter each
  Business Unit Admin's countries and each Executive's campaigns on the Team access page
  (ticket 3), then switch it on; switch it off at once if someone's scope is wrong.
- Ticket 4 needs migrations `AddAccessControlSettingsAndTierNames`,
  `RemoveRetiredStaffRoles` and `LowerDefaultMinimumActiveSuperUsers`. The old roles (admin, hr,
  finance, management, mps) are deleted once nobody holds them; the migration refuses to run
  otherwise. The minimum number of active Super Users starts at 1, because the client runs with
  one Super User; a developer can raise it on the Rules tab.
- Migration `SplitContactSmsAndBackupsAccessModules` gives Contact SMS (from bulk_communications)
  and Backups (from system_logs) their own modules, copying each role's and person's level so
  nobody gains or loses access. The notification on/off switches move from settings write to
  global_announcements manage (shown as "App notifications"); both default to Super Users only.
  Bulk and automatic call settings move from settings write to developer_tools, so Super Users
  no longer see those two Settings tabs until a developer hands them on.
- Migration `NarrowTierDefaultLevels` applies the defaults revised on 2026-12-10 (grid above):
  Super Users lose calls and SMS, contact SMS, app notifications, audit log, reference data and
  system logs; Business Unit Admins lose calls and SMS. A developer can give them back per
  role on the Default levels tab or per person on Team access.
- Production staff after the release (tier move first: both current admins become Super Users):
  1. The developer account stays developer.
  2. On Users, change the second admin from Super User to Business Unit Admin; then on Team
     access give them Saudi Arabia.
  3. On Users, invite the new Business Unit Admin; then on Team access give them Saudi Arabia.
  4. Switch scoping on in App Settings so the countries take effect.

## Open points

- A "Pakistan business unit": Pakistan is not a destination country. Either add it as one,
  or treat that team as Admins scoped to several countries.
- Candidates with no assignment yet: visible to Super Users by default (rule above).
- Admin-to-country mapping for the org chart: Rozina Sadique, Falak Bashir, Muhammad Omer.
