# Credentials

## Postmark API token

Missive uses the same credential as `postmark-rails` to send messages. Follow the [`postmark-rails` configuration instructions](https://github.com/ActiveCampaign/postmark-rails?tab=readme-ov-file#installation) to set up your Postmark API credentials, e.g.:

```yaml
postmark_api_token: your-server-api-token
```

## Webhook secret

The [webhooks endpoint](/reference/postmark/webhooks) reads its shared secret from `Rails.application.credentials.postmark.webhooks_secret`:

```yaml
postmark:
  webhooks_secret: a-long-random-string
```

Generate one with `bin/rails secret`, and set the same value in the `X-Postmark-Secret` custom header of your Postmark webhooks.

::: danger
Always set `postmark.webhooks_secret` in every environment where the engine is mounted. Without it, the endpoint refuses every request.
:::

## `Missive.configure`

To read these values from elsewhere, set them in an initializer, e.g. `config/initializers/missive.rb`:

```rb
Missive.configure do |config|
  # Server API token used to send messages
  config.postmark_api_token = ENV["POSTMARK_API_TOKEN"]
  # Shared secret expected in the X-Postmark-Secret header of webhooks
  config.webhooks_secret = ENV["POSTMARK_WEBHOOKS_SECRET"]
end
```

A setting left unset falls back to the credentials above.

Unsubscribing has its own settings, `unsubscribe_url` and `unsubscribe_kept_suppressions`: see [Unsubscribing](/guide/unsubscribing#making-it-your-own). Sending has `recipient_variables`: see [Sending messages](/guide/sending-messages#per-recipient-variables). Click tracking has `click_burst_links`, `click_burst_window`, `click_delivery_window`, `click_retention` and `queue_name`: see [Click tracking](/guide/click-tracking#settings).

`Missive.stamp_client` returns a [Stamp API client](/reference/postmark/stamp) with the configured token, and raises `Missive::ConfigurationError` when there is none.
