# Unsubscribing

Each message carries an unsubscribe link for the recipient's [subscription](/reference/models/subscription). Unsubscribing suppresses that subscription only: the subscriber and their other lists stay as they are.

## The link

```rb
subscription.unsubscribe_url(message:)
# => "https://your-app.example/missive/u/<token>/<message id>"
```

The engine must be [mounted](/getting-started#mount-the-engine) under its default name (`mount Missive::Engine => "/missive"`). The host comes from your app's routes or mailer `default_url_options`.

The token never expires, so that the link still works from an old email. The message ID is optional: it counts the unsubscribe in that message's stats.

Use the same URL in the `List-Unsubscribe` header, with `List-Unsubscribe-Post: List-Unsubscribe=One-Click`, so that mail clients can show their own unsubscribe button ([RFC 8058](https://www.rfc-editor.org/rfc/rfc8058)).

## What happens

| Request | Effect |
| --- | --- |
| `GET /missive/u/:token(/:message_id)` | shows a confirm page. Mail scanners open every link of an email, so a GET never unsubscribes. |
| `POST /missive/u/:token(/:message_id)` | suppresses the subscription with the `manual_suppression` reason, and the dispatch of the message in the link (or else the latest dispatch of the list to this subscriber) |
| `POST` with `List-Unsubscribe=One-Click` | the same, answered with a bare `204 No Content` |

A suppression in `unsubscribe_kept_suppressions` stays as it is: by default a hard bounce, a spam complaint, or an earlier unsubscribe. An invalid token, or the token of a destroyed subscription, gets a `404`.

## Making it your own

The default pages are plain, with English texts (`missive.unsubscribes.*` in your locale files). To serve the links from your app, with its layout and session, include `Missive::Unsubscribing` in your own controller and override what you need:

```rb
# config/routes.rb
get "unsubscribe/:token(/:message_id)", to: "unsubscribes#show", as: :unsubscribe
post "unsubscribe/:token(/:message_id)", to: "unsubscribes#create"
```

```rb
# app/controllers/unsubscribes_controller.rb
class UnsubscribesController < ApplicationController
  include Missive::Unsubscribing
  # With Rails' authentication generator: unsubscribing works without signing in
  allow_unauthenticated_access

  private

  # The form must POST to form_url
  def render_unsubscribe_page(subscription, form_url)
    render "unsubscribes/show", locals: {list: subscription.list, form_url:}
  end

  def after_unsubscribe(subscription)
    redirect_to root_path, notice: "You won't receive #{subscription.list.name} anymore."
  end

  def invalid_unsubscribe_link
    redirect_to root_path, alert: "This unsubscribe link is invalid."
  end

  # Where the link carries the message ID, if not in :message_id
  def unsubscribe_message_id
    super || params[:message]
  end
end
```

Then point the links to that route:

```rb
# config/initializers/missive.rb
Missive.configure do |config|
  config.unsubscribe_url = ->(token, message_id) do
    Rails.application.routes.url_helpers.unsubscribe_url(token, message_id)
  end

  # Suppressions an unsubscribe leaves as they are (this is the default)
  config.unsubscribe_kept_suppressions = %w[hard_bounce spam_complaint manual_suppression]
end
```
