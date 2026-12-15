# List

A list of subscribers, i.e. a newsletter. It uses a specific [Message Stream](https://postmarkapp.com/developer/api/message-streams-api) to send messages through Postmark.

## Columns

| Column | Type | Notes |
| --- | --- | --- |
| `name` | string | required, unique |
| `description` | string | shown after the name by `full_name` |
| `visibility` | integer | enum: `public` or `private` (default) |
| `default_list` | boolean | at most one list, default `false` |
| `preview_list` | boolean | at most one list, default `false` |
| `sender_id` | bigint | default [sender](/reference/models/sender), required |
| `postmark_message_stream_id` | string | Postmark Message Stream used to send messages |
| `subscriptions_count` | integer | counter cache, default `0` |
| `messages_count` | integer | counter cache, default `0` |
| `last_message_sent_at` | timestamp | |

## Associations

- `belongs_to :sender` → [Sender](/reference/models/sender)
- `has_many :subscriptions, dependent: :destroy` → [Subscription](/reference/models/subscription)
- `has_many :subscribers, through: :subscriptions` → [Subscriber](/reference/models/subscriber)
- `has_many :messages, dependent: :destroy` → [Message](/reference/models/message)

## Validations

- `name` presence and uniqueness (also a unique index)
- `sender` presence (required `belongs_to`)

## Visibility

The `visibility` enum is prefixed, as `public` and `private` are Ruby keywords: `list.visibility_public?`, `Missive::List.visibility_private`. A new list is private, so that it stays hidden until it is made public. What a visibility means is up to your app, e.g. which lists a subscription form offers.

## Default and preview lists

- `Missive::List.default`: the default list, e.g. the one a subscription form subscribes to
- `Missive::List.preview`: the list to send a message to before its real send, to check it

Marking a list as default (or preview) unmarks the previous one. Partial unique indexes keep at most one of each.

## Scopes and methods

- `ordered`: the default list first, then public lists, then private lists, each by name
- `full_name`: the name followed by the description in parentheses, e.g. `"Weekly (every Friday)"`
- `to_s`: the name

::: tip
`subscriptions_count` and `subscribers` include suppressed subscriptions. Use `list.subscriptions.not_suppressed` for active ones.
:::
