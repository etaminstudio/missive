module Missive
  # Sending a message to the subscribers of its list, through Postmark's bulk
  # API: one call per chunk of recipients, the mail as the shared body, each
  # recipient with their own template model and unsubscribe headers.
  module Sendable
    extend ActiveSupport::Concern

    class AlreadySentError < StandardError; end

    # Postmark's bulk API takes at most 500 messages per call
    SEND_CHUNK_SIZE = 500

    # Sends `mail` (a Mail::Message with from, subject and body) to every
    # reachable subscriber of the list. To vary the body per audience, pass
    # variants instead: an Array of [mail, subscriber_ids] pairs, each mail
    # going to the reachable subscribers among its subscriber_ids.
    #
    # Records one dispatch per recipient. The bulk API answers without
    # per-recipient IDs: the first webhook about each dispatch fills in its
    # postmark_message_id.
    def send!(mail_or_variants, stamp: Missive.stamp_client)
      raise AlreadySentError, "message #{id} was already sent" if sent?

      variants = mail_or_variants.is_a?(Array) ? mail_or_variants : [[mail_or_variants, nil]]
      now = Time.current

      variants.each do |mail, subscriber_ids|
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
      record_dispatches(chunk, now)
    rescue ::Postmark::ApiInputError
      # One address Postmark refuses fails the whole call: send one by one,
      # so that the rest of the chunk still goes out, and quarantine the
      # refused addresses
      chunk.each do |pair|
        stamp.deliver_message_in_bulk(mail, recipient_entries([pair]))
        record_dispatches([pair], now)
      rescue ::Postmark::ApiInputError
        quarantine([pair])
      end
    end

    # Postmark replaces the {{{placeholders}}} of the shared body with each
    # recipient's template model: {{{unsubscribe_url}}}, and the app's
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
          "TemplateModel" => {"unsubscribe_url" => url, **variables},
          "Headers" => [
            {"Name" => "List-Unsubscribe", "Value" => "<#{url}>"},
            {"Name" => "List-Unsubscribe-Post", "Value" => "List-Unsubscribe=One-Click"}
          ]
        }
      end
    end

    # ID and email of the reachable subscribers among subscriber_ids (all of
    # the list's when nil). Addresses Postmark would refuse are quarantined
    # rather than sent to certain rejection.
    def sendable_subscribers(subscriber_ids)
      subscribers = list.subscribers.not_suppressed.merge(Subscription.not_suppressed)
      subscribers = subscribers.where(id: subscriber_ids) if subscriber_ids
      pairs = subscribers.order(:id).pluck(:id, :email)

      pairs, invalid = pairs.partition { |_id, email| EmailFormat.valid?(email) }
      quarantine(invalid) if invalid.any?
      pairs
    end

    def quarantine(pairs)
      Rails.logger.warn("Missive: suppressing #{pairs.size} address(es) Postmark refuses, for message #{id}: #{pairs.map(&:last).join(", ")}")
      Subscriber.where(id: pairs.map(&:first)).find_each { |subscriber| subscriber.suppress!(reason: :invalid_email) }
    end

    # One row per recipient: the caller resets the dispatches counter
    def record_dispatches(chunk, now)
      rows = chunk.map do |subscriber_id, _email|
        {message_id: id, sender_id:, subscriber_id:, sent_at: now, postmark_message_stream_id:}
      end
      Dispatch.insert_all(rows, record_timestamps: true)
    end
  end
end
