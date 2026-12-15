# Subscriber

A person who has opted in to receiving emails or has been added manually, optionally associated with a `User` from the host app.

## Columns

| Column | Type | Notes |
| --- | --- | --- |
| `email` | string | required, unique whatever its case |
| `first_name` | string | |
| `last_name` | string | |
| `user_id` | bigint | host app `User`, optional |
| `suppressed_at` | timestamp | see [Suppressible](/reference/concerns/suppressible) |
| `suppression_reason` | integer | enum, see [Suppressible](/reference/concerns/suppressible), plus `invalid_email` |

## Included concerns

[Suppressible](/reference/concerns/suppressible)

## Associations

- `belongs_to :user, class_name: "::User", optional: true`
- `has_many :subscriptions, dependent: :destroy` → [Subscription](/reference/models/subscription)
- `has_many :lists, through: :subscriptions` → [List](/reference/models/list)
- `has_many :dispatches, dependent: :destroy` → [Dispatch](/reference/models/dispatch)

## Validations

- `email` presence and uniqueness. Emails are stripped and downcased on every write and query, and a unique index on `lower(email)` backs the validation.
- `email` format, when the email is written: Postmark refuses some addresses, and one refused address fails a whole bulk request. `Missive::EmailFormat.valid?(email)` applies Postmark's rules, and also requires a dot in the domain. An existing invalid address can still be updated, e.g. suppressed with the `invalid_email` reason.

## Scopes

- `ordered`: newest first, ties broken by id, for a stable pagination

## Creating from a User

See [`init_subscriber`](/reference/concerns/user#init-subscriber).
