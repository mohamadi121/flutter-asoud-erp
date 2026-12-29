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
This is not final completion of all axes. The existing branch 53033b9 was explicitly fetched and merged after discovering the
main-only local fetch refspec. Its PDF/image previews and organization inventory are
preserved. Inventory now uses the central attachments.inventory.read action and adds
owner/type/date/status filters. Request rows reuse the attachment preview/download
component and open the existing request detail. Previews close on scope changes.
Both supplementary patches (19 files total) were found in Downloads and reviewed.
Form uploads now show per-file status and completed count, preserve successes, stop
remaining files, and retry failed transfers using memory only. Access changes clear
pending bytes. The edit form uses the preserved-scope restore contract; the patch
that restored files as general attachments was not applied. Atomic request uploads
still have no independent per-file transport percentage; all-module cache/viewer
coverage remains open. No claim is made that all 22 axes are complete.

Tests were edited but not run. No build, analyzer, CI, screenshot/layout execution or
server deployment was performed. Colors, typography, navigation and headers are unchanged.


Graph refresh exited 0 (21,223 nodes / 32,542 edges). It repaired 153 malformed graph fields,
without dropping nodes or edges; semantic documentation labels were not regenerated.
`git diff --check` found no whitespace errors. These are not runtime test results.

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
- `lib/features/dashboard/presentation/pages/attachment_inventory_page.dart`
- `lib/features/dashboard/presentation/pages/settings_dashboard_content.dart`
- `lib/features/directives/data/directive_repository.dart`
- `lib/features/directives/domain/directive_models.dart`
- `lib/features/directives/presentation/directive_pages.dart`
- `lib/features/directives/presentation/widgets/directive_widgets.dart`
- `lib/features/form_builder/form_runtime/field_inputs/file_inputs.dart`
- `lib/features/form_builder/form_runtime/traffic_request_details.dart`
- `lib/features/hr/data/personnel_repository.dart`
- `lib/features/secretariats/presentation/letter_pages.dart`
- `lib/features/workflows/data/generic_request_repository.dart`
- `lib/features/workflows/data/repositories/frappe_workflow_task_repository.dart`
- `lib/features/workflows/presentation/cubit/workflow_task_detail_cubit.dart`
- `lib/features/workflows/presentation/pages/generic_request_page.dart`
- `lib/features/workflows/presentation/widgets/request_attachments.dart`
- `lib/features/workflows/presentation/widgets/request_detail_scaffold.dart`
- `lib/features/workflows/presentation/widgets/request_field_widgets.dart`
- `lib/features/workflows/presentation/widgets/request_form_controller.dart`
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
