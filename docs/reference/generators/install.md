# Installer

```bash
bin/rails generate missive:install
```

Copies Missive's migrations into your application, starting with `db/migrate/<timestamp>_install_missive.rb`. Run `bin/rails db:migrate` afterwards.

## Upgrading

New versions of Missive can add migrations. After upgrading the gem, run the installer again with `--skip`, to copy only the migrations your app doesn't have yet:

```bash
bin/rails generate missive:install --skip
bin/rails db:migrate
```

Some migrations check existing data first, and stop with a message listing what to fix:

- `add_settings_to_missive_lists` makes list names unique: rename lists that share a name.
- `add_unique_email_index_to_missive_subscribers` strips and downcases emails, and makes them unique: merge subscribers whose emails only differ by case or spaces.

## Tables

| Table | Model |
| --- | --- |
| `missive_senders` | [Sender](/reference/models/sender) |
| `missive_subscribers` | [Subscriber](/reference/models/subscriber) |
| `missive_subscriptions` | [Subscription](/reference/models/subscription) |
| `missive_lists` | [List](/reference/models/list) |
| `missive_messages` | [Message](/reference/models/message) |
| `missive_dispatches` | [Dispatch](/reference/models/dispatch) |

`missive_subscribers.user_id` has a foreign key to your `users` table, so the `users` table must exist before you run the migration. `missive_senders.user_id` has no foreign key constraint.
