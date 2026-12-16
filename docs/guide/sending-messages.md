# Sending messages

## Creating a message

A [`Message`](/reference/models/message) belongs to a list and a sender:

```rb
message = list.messages.create!(subject: "Hello world!", sender: list.sender, postmark_message_stream_id: "broadcast")
```

## Sending it

Render the mail with your own mailer, then send it to the list's subscribers:

```rb
mail = NewsletterMailer.issue(message).message # a Mail::Message, with from, subject and body
message.send!(mail)
```

`send!` goes through Postmark's [Bulk Email API](https://postmarkapp.com/developer/api/bulk-email), 500 recipients per call (`Missive::Message::SEND_CHUNK_SIZE`). The mail is the shared body. It goes on the message's `postmark_message_stream_id`, or on the mail's own stream when the message has none.

- **Recipients**: the subscribers of the list whose subscriber and subscription are not suppressed.
- **Dispatches**: one per recipient, with `sent_at`. The bulk API answers without per-recipient IDs: the first [webhook](/guide/webhooks) about each dispatch fills in its `postmark_message_id`.
- **Addresses Postmark refuses**: an address that fails `Missive::EmailFormat` is not sent to, and its subscriber is suppressed with the `invalid_email` reason. When Postmark refuses a whole call over an address anyway, Missive sends that chunk one by one and suppresses the refused addresses the same way. When it refuses them all, or answers with an error about the request itself (an unconfirmed sender signature, an unknown stream…), `send!` raises and suppresses nobody.
- **Running it again**: a send that stopped halfway can run again. Subscribers who already have a dispatch of the message are left out. Don't run two sends of the same message at the same time.
- **Once only**: the message and the list get `sent_at` / `last_message_sent_at`. Sending a message again raises `Missive::Message::AlreadySentError`.

### Variants

To vary the body per audience, pass `[mail, subscriber_ids]` pairs. Each mail goes to the reachable subscribers among its IDs. A subscriber in several variants gets the first one only:

```rb
message.send!([
  [member_mail, list.subscribers.where.not(user_id: nil).ids],
  [guest_mail, list.subscribers.where(user_id: nil).ids]
])
```

## Per-recipient variables

Postmark replaces the `{{{placeholders}}}` of the shared body with each recipient's values.

Missive gives each recipient `{{{unsubscribe_url}}}`, their [unsubscribe link](/guide/unsubscribing) for this message. The same URL goes in the `List-Unsubscribe` and `List-Unsubscribe-Post` headers, so that mail clients show their own unsubscribe button ([RFC 8058](https://www.rfc-editor.org/rfc/rfc8058)).

Add your own variables with a setting:

```rb
# config/initializers/missive.rb
Missive.configure do |config|
  config.recipient_variables = ->(subscription, message) do
    {"email" => subscription.subscriber.email}
  end
end
```

## Click tracking

`send!(mail, track_clicks: true)` turns the links of the mail into redirects that count clicks: see [Click tracking](/guide/click-tracking).

## The Stamp client

The low-level [Stamp API client](/reference/postmark/stamp) can also send any bulk email:

```rb
Missive.stamp_client.deliver_in_bulk(
  from: "sender@example.com",
  subject: "Hello {{name}}",
  html_body: "<p>Hello {{name}}</p>",
  text_body: "Hello {{name}}",
  messages: [
    {to: "jane.doe@example.com", template_model: {name: "Jane"}},
    {to: "john.doe@example.com", template_model: {name: "John"}}
  ]
)
```
