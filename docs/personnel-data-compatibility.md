# Personnel data compatibility

The personnel directory and file use `employee_id` for the native employment
and `profile_id` for the historical ASOUD profile. `person_id` identifies the
shared person. `shared_person_code` and `personnel_number` retain string values
including leading zeroes. A nested legacy `organization.employee_number`
remains a display fallback. An account's `user_id` is independent of the
employment and can be absent.

The modern registration screen uses the `personnel_registration` capability
advertised by `party.get_form_options(company)`. Older installations keep their
existing registration path. In the modern flow, the selected company and
branch are carried separately. The verified lookup, approved code allocation
and insurance actions require an online response. A new employment can open
its file using the returned `employee_id` while account provisioning remains
optional. Native-only personnel expose which fields they can edit.

The HR and Party repositories bind their server snapshots to the server, user,
and selected office. Loading a new employment in a different authorized company
uses the live personnel file endpoint. Offline caches retain directory data and
lightweight file summaries. Insurance, account credentials, full bank numbers,
financial records, and downloaded attachment bytes use the server path. A file
the user deliberately attaches to a waiting record can remain in that
operation's original outbox until it is sent or discarded.

A queued request keeps its original server, user and company. After an office
change the queue sends only matching company-scoped rows and the server applies
its current access rules. Existing pending rows are kept. For older HR/Party
rows whose company was never stored and cannot be recovered from their payload,
automatic replay stays blocked. Such rows remain visible to their original
owner for review or explicit discarding. Cached snapshots from before scoped
storage are bypassed for signed-in accounts and repopulate on the next
successful request.

The dispatcher keeps a stable request ID for replay. A stale revision is
reported as a conflict and leaves the operation available for review. A queued
result is distinct from an acknowledgement received from the server.
