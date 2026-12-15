## [Unreleased]

- Add `Missive.configure`, with the `postmark_api_token` and `webhooks_secret` settings, and `Missive.stamp_client`
- Webhooks: refuse every request when no secret is configured
- Webhooks: respond 200 to events about unknown records, so that Postmark stops retrying them
- Webhooks: find a dispatch sent without a message ID (bulk sends) through its subscriber, and record the ID

## [0.0.4] - 2026-02-04

- Fix associations collision checks and configuration

## [0.0.3] - 2026-02-04

- Add associations collision checks and configuration

## [0.0.2] - 2025-12-14

- Add install generator
- Add Postmark Bulk API implementation

## [0.0.1] - 2025-10-14

- First release: base models, database structure

## [0.0.1.pre] - 2025-09-30

- First commit
