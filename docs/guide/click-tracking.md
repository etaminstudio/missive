# Click tracking

Missive can count the clicks on the links of a message, per link and per recipient, and tell apart the clicks of mail scanners.

## Sending with tracked links

```rb
message.send!(mail, track_clicks: true)
```

Each `http(s)` link of the mail becomes a short redirect, `/missive/c/:token/:recipient_token`, registered as a [`Missive::Link`](#links). Postmark replaces `{{{recipient_token}}}` with each recipient's token. This works on the HTML and text parts of a multipart mail, or on the body of a single-part one. In the text part, punctuation right after a URL stays out of the link.

Some links are left as they are:

- unsubscribe links: an unsubscribe is not a click, and the link must work without the redirect;
- URLs with a `{{placeholder}}`: Postmark fills it in the mail, but the redirect's stored target would keep it;
- redirects already, when a mail is tracked again.

The engine must be mounted under its default name, and the app's routes or mailer `default_url_options` must give a host, as for [unsubscribe links](/guide/unsubscribing#the-link).

## The redirect

A click records a `Missive::Click`, then redirects to the link's URL. Only the URLs registered at send time are reachable: the redirect can't send anyone to an arbitrary URL.

- **The recipient**: the token is the subscriber ID with a short signature. A click counts for a recipient only with a valid token of someone who received the message. The click is still counted otherwise, without a recipient.
- **Personal data**: a click keeps the user agent and the client's network (`/24` in IPv4, `/48` in IPv6), never the full address.
- **HEAD requests**: mail scanners often probe links with `HEAD`, which redirects without counting.
- **An unknown token** redirects to the app's root.

The recipient's dispatch gets `clicked_at`, the time of their first click by a person.

## Clicks by scanners

Mail services and security tools open the links of the emails they receive, sometimes with a real browser. A click counts as automated when it comes from:

- a self-declared crawler (from its user agent, with [crawler_detect](https://github.com/loadkpi/crawler_detect));
- a burst: the same recipient opening `click_burst_links` different links within `click_burst_window` (3 links in 10 seconds by default);
- the `click_delivery_window` after the delivery to the recipient's server (30 seconds by default), before anyone could have read the email.

## Stats

```rb
stats = Missive::ClickStats.new(message)
stats.rows # one row per link, in email order: link, clicks, clickers, automated
stats.clickers_count # recipients with at least one click by a person
```

## Consolidation

Raw clicks are tied to recipients. After `click_retention` (30 days by default), `Missive::ConsolidateClicks` reduces a message's clicks to counters on its links, and deletes them. The stats then read the counters. A click on a consolidated link only moves its counter. A click recorded during a consolidation is added to the counters at the next run.

Schedule `Missive::ConsolidateClicksJob` once a day with your job backend. It runs on the `queue_name` setting, or on your app's default queue.

## Settings

```rb
# config/initializers/missive.rb
Missive.configure do |config|
  config.click_burst_links = 3
  config.click_burst_window = 10.seconds
  config.click_delivery_window = 30.seconds
  config.click_retention = 30.days
  config.queue_name = "low"
end
```

## Links

| Column | Type | Notes |
| --- | --- | --- |
| `message_id` | bigint | required |
| `url` | text | required, unique per message |
| `position` | integer | order of first appearance in the mail |
| `token` | string | unique, in the redirect's URL |
| `clicks_count`, `clickers_count`, `automated_clicks_count` | integer | filled in at consolidation |
| `consolidated_at` | timestamp | |
