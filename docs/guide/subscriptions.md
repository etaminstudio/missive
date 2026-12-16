# Subscribers & subscriptions

A [`Subscriber`](/reference/models/subscriber) is identified by their email address. They can subscribe to any number of [lists](/reference/models/list) through [subscriptions](/reference/models/subscription).

## From a User

If you've [connected your User model](/guide/user-model):

```rb
user = User.first
list = Missive::List.first

# Make sure the User has an associated Missive::Subscriber:
# - if one exists with the same email, associate it
# - else create a new subscriber with the same email
user.init_subscriber

# List the subscriptions
user.missive_subscriptions # returns a `Missive::Subscription` collection

# List the lists the user has a subscription to (suppressed or not)
user.missive_subscribed_lists # returns a `Missive::List` collection

# List the lists the user has unsubscribed from
user.missive_unsubscribed_lists # returns a `Missive::List` collection

# Subscribe to an existing Missive::List
user.missive_subscriber.subscriptions.create!(list:)

# Unsubscribe from the list
user.missive_subscriptions.find_by(list:).suppress!(reason: :manual_suppression)
```

::: tip
`missive_subscribed_lists` returns every list with a subscription, including suppressed ones. To get only active subscriptions, use the `not_suppressed` scope: `user.missive_subscriptions.not_suppressed`.
:::

## Without a User

Subscribers don't need a `User`: you can manage them directly, for instance for people signing up with only an email address.

```rb
subscriber = Missive::Subscriber.find_or_create_by!(email: "jane.doe@example.com")
subscriber.subscriptions.create!(list:)
```

A subscriber can only be subscribed once to a given list.

## Suppressions

Subscribers, subscriptions and dispatches are [suppressible](/reference/concerns/suppressible): instead of being deleted, they are flagged with a `suppressed_at` timestamp and a `suppression_reason`.

| Suppressed record | Meaning |
| --- | --- |
| `Subscription` | the subscriber no longer receives messages from this list |
| `Subscriber` | the subscriber's address must not receive anything (e.g. hard bounce, spam complaint) |
| `Dispatch` | the message that triggered the suppression |

```rb
subscription.suppress!(reason: :manual_suppression)
subscription.suppressed? # => true
subscription.suppression_reason # => "manual_suppression"

subscription.unsuppress!

list.subscriptions.not_suppressed # active subscriptions
```

Suppressions reported by Postmark (bounces, spam complaints, unsubscribe links) are applied automatically by the [webhooks endpoint](/guide/webhooks).

## Importing subscribers

`Missive::ImportSubscribers` subscribes many addresses to a list at once, from a CSV file or from pasted text:

```rb
result = Missive::ImportSubscribers.call(list, csv: File.read("subscribers.csv"))
result = Missive::ImportSubscribers.call(list, addresses: "jane@example.com\njohn@example.com")
```

- **CSV**: the first column is `email`, the separator a comma or a semicolon. Other columns named after a column of `missive_subscribers` (a `first_name` your app added, for example) are stored on the new subscribers, a blank cell getting the column's default. The others are ignored.
- **Pasted text**: one address per line. Blank lines and spaces around the addresses are ignored.
- **Addresses** are stored downcased. One that fails `Missive::EmailFormat` is left out and listed in `result.rejected`.
- **Idempotent**: existing subscribers are reused, and importing again subscribes nobody twice.
- **Atomic**: when a row can't be saved, nothing is.
- **Fast**: a handful of bulk queries, whatever the size of the file. They skip the models' callbacks, so `result.subscriber_ids` gives the reachable subscribers newly subscribed, to act on them yourself.
- **Suppressed addresses** (a hard bounce, a spam complaint…) are subscribed too, but they receive nothing: `result.suppressed` counts them, and `subscriber_ids` leaves them out.

| Result | |
| --- | --- |
| `ok?` | `false` when nothing was imported, with the reason in `error` |
| `read` | data rows, or lines |
| `created` | subscriptions added to the list |
| `existing` | addresses already subscribed, or repeated |
| `skipped` | rows without an email |
| `rejected` | invalid addresses |
| `suppressed` | subscribers in the file whose address is suppressed |
| `subscriber_ids` | reachable subscribers newly subscribed |
| `error` | why nothing was imported, from `missive.import_subscribers.errors.*` in your locale files |
