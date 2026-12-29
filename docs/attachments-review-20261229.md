# Private attachments — 2026-12-29

Private upload payloads now bypass the general SQLite mutation queue. Generic requests
with private uploads use the existing stable request_id over the online transport;
failed sends leave the form's selected files in memory. Legacy queued private bytes
are retained with a Persian review-required failure and never replayed automatically,
even through explicit queue retry. No unsent rows are deleted.

Request thumbnails always use the authenticated online endpoint and pass entry_name
for RecordOnly form attachments. Legacy thumbnail caches are removed only inside the
current server/user/company key prefix. The shared thumbnail evicts its MemoryImage
on disposal or scope change and ignores stale responses. Download buttons and file
selection are guarded against repeated taps; file selection reads bounded streams.

The existing request detail shows restorable files only when the server permits editing,
and enables each restore button only for allowed_actions containing restore. The same
update_request endpoint receives restore_attachments; the WorkflowRepository and FrappeApiClient interfaces are unchanged.
Concrete repository test fakes are updated for the new scope getters and optional argument.

Deploy with the paired backend branch fix/erp-attachments-20261229 and its migration.
The 22-axis status and unresolved scope are documented in the backend's
[review report](https://github.com/mohamadi121/frappe-erp-next-2/blob/fix/erp-attachments-20261229/docs/attachments-review-20261229.md).
This is not final completion of all axes. Full-file preview, per-file upload progress,
all-module cache coverage and the unavailable organization file center remain open.

Tests were edited but not run. No build, analyzer, CI, screenshot/layout execution or
server deployment was performed. Colors, typography, navigation and headers are unchanged.

## Static review and graph refresh

Latest origin/main was fetched again before committing; the base SHA above is unchanged. `git diff --check` reported no whitespace errors after corrections. No runtime verification was performed.

`graphify update .` exited 0: 21,153 nodes, 32,430 edges, 719 communities. It repaired 387 malformed graph fields, skipped 0 nodes/edges, and reported community-label changes. Semantic documentation labels were not regenerated.

## Changed files

- `CHANGELOG.md`
- `docs/attachments-review-20261229.md`
- `graphify-out/GRAPH_REPORT.md`
- `graphify-out/graph.html`
- `graphify-out/graph.json`
- `graphify-out/manifest.json`
- `lib/core/network/frappe_client.dart`
- `lib/core/offline/offline_mutation_store.dart`
- `lib/core/offline/offline_sync_service.dart`
- `lib/core/offline/private_upload_policy.dart`
- `lib/features/workflows/data/generic_request_repository.dart`
- `lib/features/workflows/presentation/widgets/request_attachments.dart`
- `lib/features/workflows/presentation/widgets/request_detail_scaffold.dart`
- `test/features/request_templates/test_support.dart`
- `test/features/workflows/generic_request_form_test.dart`
- `test/features/workflows/generic_request_page_templates_test.dart`
- `test/features/workflows/generic_request_repository_templates_test.dart`
- `test/features/workflows/generic_request_repository_test.dart`
- `test/features/workflows/request_certificate_test.dart`
- `test/features/workflows/request_comment_refusal_test.dart`
- `test/features/workflows/request_detail_scaffold_test.dart`
- `test/features/workflows/request_execution_test.dart`
- `test/features/workflows/request_link_fields_test.dart`
- `test/features/workflows/request_list_view_test.dart`
- `test/features/workflows/request_returned_correction_test.dart`
- `test/features/workflows/request_void_test.dart`
- `test/features/workflows/task_to_request_view_test.dart`
- `test/ui/request_flow_pages_test.dart`
