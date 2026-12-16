## [Unreleased]

- Import subscribers to a list from a CSV file or pasted addresses: `Missive::ImportSubscribers`. New dependency: csv

- Click tracking: `send!(mail, track_clicks: true)` turns the links into redirects that count clicks per link and per recipient, telling scanners apart. `Missive::ClickStats`, and `Missive::ConsolidateClicksJob` to reduce old clicks to counters. New tables: run `bin/rails generate missive:install --skip`. New dependency: crawler_detect. Settings: `click_burst_links`, `click_burst_window`, `click_delivery_window`, `click_retention`, `queue_name`

- Send a message to its list: `Message#send!(mail)`, or per-audience variants, through Postmark's bulk API, with per-recipient unsubscribe links and RFC 8058 headers. Refused addresses are suppressed with `invalid_email`. Setting: `recipient_variables`

- Unsubscribe from one list: `/missive/u/:token(/:message_id)`, with a confirm page and one-click unsubscribes (RFC 8058), or from an app's own controller with `Missive::Unsubscribing`. `Subscription#unsubscribe_url` builds the link. Settings: `unsubscribe_kept_suppressions`, `unsubscribe_url`

- Add migrations to the installer: run `bin/rails generate missive:install --skip` after upgrading
- Lists: `description`, `visibility` (public or private), default and preview lists, unique names, `ordered`
- Subscribers: normalized and unique emails, Postmark's email format (`Missive::EmailFormat`) and the `invalid_email` suppression reason, `ordered`. Creating or changing a subscriber with an email Postmark refuses now raises `ActiveRecord::RecordInvalid`, including through `init_subscriber`.
- Senders: normalized emails
- Subscriptions: `generates_token_for :unsubscribe`
- Webhooks: ignore events about sends to the preview list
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
