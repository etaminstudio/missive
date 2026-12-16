module Missive
  # Sending a message to the subscribers of its list, through Postmark's bulk
  # API: one call per chunk of recipients, the mail as the shared body, each
  # recipient with their own template model and unsubscribe headers.
  module Sendable
    extend ActiveSupport::Concern

    class AlreadySentError < StandardError; end

    # Postmark's bulk API takes at most 500 messages per call
    SEND_CHUNK_SIZE = 500

    # Errors about one address, which the one-by-one fallback quarantines.
    # Any other error is about the request itself (a bad From, an unknown
    # stream…): it stops the send.
    ADDRESS_ERRORS = [::Postmark::InvalidEmailRequestError, ::Postmark::InactiveRecipientError].freeze

    # Sends `mail` (a Mail::Message with from, subject and body) to every
    # reachable subscriber of the list. To vary the body per audience, pass
    # variants instead: an Array of [mail, subscriber_ids] pairs, each mail
    # going to the reachable subscribers among its subscriber_ids. A
    # subscriber in several variants gets the first one only.
    #
    # Records one dispatch per recipient. The bulk API answers without
    # per-recipient IDs: the first webhook about each dispatch fills in its
    # postmark_message_id.
    #
    # A send that stopped halfway (a timeout, an error about the request)
    # can be run again: subscribers with a dispatch are left out. Two sends
    # of the same message must not run at the same time.
    #
    # With track_clicks, the links of each mail first become click-counting
    # redirects (ClickTrackable).
    def send!(mail_or_variants, stamp: Missive.stamp_client, track_clicks: false)
      raise AlreadySentError, "message #{id} was already sent" if sent?

      variants = mail_or_variants.is_a?(Array) ? mail_or_variants : [[mail_or_variants, nil]]
      now = Time.current

      variants.each do |mail, subscriber_ids|
        track_links(mail) if track_clicks
        # The webhooks find dispatches by the stream Postmark sent on. Cleared
        # first: setting the header again would add a second one.
        if postmark_message_stream_id.present?
          mail["MESSAGE-STREAM"] = nil
          mail.message_stream = postmark_message_stream_id
        end
        sendable_subscribers(subscriber_ids).each_slice(self.class::SEND_CHUNK_SIZE) do |chunk|
          deliver_chunk(stamp, mail, chunk, now)
        end
      end

      self.class.reset_counters(id, :dispatches)
      update!(sent_at: now)
      list.update!(last_message_sent_at: now)
    end

    private

    def deliver_chunk(stamp, mail, chunk, now)
      bulk = stamp.deliver_message_in_bulk(mail, recipient_entries(chunk))
      Rails.logger.info("Missive bulk request #{bulk[:id]} (#{bulk[:status]}): #{chunk.size} recipients for message #{id}")
      record_dispatches(mail, chunk, now)
    rescue *ADDRESS_ERRORS
      deliver_one_by_one(stamp, mail, chunk, now)
    end

    # One address Postmark refuses fails the whole call: send one by one, so
    # that the rest of the chunk still goes out, and quarantine the refused
    # addresses. When Postmark refuses them all, the request itself is at
    # fault, not the addresses: nobody is quarantined.
    def deliver_one_by_one(stamp, mail, chunk, now)
      error = nil
      refused = chunk.select do |pair|
        stamp.deliver_message_in_bulk(mail, recipient_entries([pair]))
        record_dispatches(mail, [pair], now)
        false
      rescue *ADDRESS_ERRORS => error
        true
      end
      raise error if chunk.size > 1 && refused.size == chunk.size

      quarantine(refused) if refused.any?
    end

    # Postmark replaces the {{{placeholders}}} of the shared body with each
    # recipient's template model: {{{unsubscribe_url}}}, {{{recipient_token}}}
    # (in tracked links, see Link#redirect_url), and the app's
    # Missive.config.recipient_variables. The same unsubscribe URL rides the
    # List-Unsubscribe headers, for the inbox's own button (RFC 8058).
    def recipient_entries(chunk)
      subscriptions = Subscription.includes(:subscriber)
        .where(list_id:, subscriber_id: chunk.map(&:first)).index_by(&:subscriber_id)

      chunk.map do |subscriber_id, email|
        subscription = subscriptions.fetch(subscriber_id)
        url = subscription.unsubscribe_url(message: self)
        variables = Missive.config.recipient_variables&.call(subscription, self) || {}

        {
          "To" => email,
          "TemplateModel" => {"unsubscribe_url" => url, "recipient_token" => RecipientToken.generate(subscriber_id), **variables},
          "Headers" => [
            {"Name" => "List-Unsubscribe", "Value" => "<#{url}>"},
            {"Name" => "List-Unsubscribe-Post", "Value" => "List-Unsubscribe=One-Click"}
          ]
        }
      end
    end

    # ID and email of the reachable subscribers among subscriber_ids (all of
    # the list's when nil) who have no dispatch of this message yet.
    # Addresses Postmark would refuse are quarantined rather than sent to
    # certain rejection.
    def sendable_subscribers(subscriber_ids)
      subscribers = list.subscribers.not_suppressed.merge(Subscription.not_suppressed)
        .where.not(id: dispatches.select(:subscriber_id))
      subscribers = subscribers.where(id: subscriber_ids) if subscriber_ids
      pairs = subscribers.order(:id).pluck(:id, :email)

      # EmailFormat expects normalized addresses, which rows inserted in bulk
      # may not be
      pairs, invalid = pairs.partition { |_id, email| EmailFormat.valid?(email.to_s.strip.downcase) }
      quarantine(invalid) if invalid.any?
      pairs
    end

    def quarantine(pairs)
      ids = pairs.map(&:first)
      Rails.logger.warn("Missive: suppressing subscribers #{ids.join(", ")}, whose address Postmark refuses, for message #{id}")
      Subscriber.where(id: ids).find_each { |subscriber| subscriber.suppress!(reason: :invalid_email) }
    end

    # One row per recipient: the caller resets the dispatches counter
    def record_dispatches(mail, chunk, now)
      stream = postmark_message_stream_id.presence || mail.message_stream
      rows = chunk.map do |subscriber_id, _email|
        {message_id: id, sender_id:, subscriber_id:, sent_at: now, postmark_message_stream_id: stream}
      end
      Dispatch.insert_all(rows, record_timestamps: true)
    end
  end
end
