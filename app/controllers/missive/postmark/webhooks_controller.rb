module Missive
  class Postmark::WebhooksController < ApplicationController
    skip_forgery_protection

    class RecipientNotMatching < StandardError; end

    before_action :verify_webhook
    before_action :set_payload, only: :receive

    rescue_from RecipientNotMatching, with: :handle_bad_request
    rescue_from ActiveRecord::RecordNotFound, with: :handle_not_found
    rescue_from NoMatchingPatternError, with: :handle_no_matching_pattern

    def receive
      case @payload
      in {RecordType: "Open", ReceivedAt: opened_at}
        set_subscriber! && set_dispatch! && check_dispatch_recipient!
        @dispatch.update!(opened_at:)
      in {RecordType: "Delivery", DeliveredAt: delivered_at}
        set_subscriber! && set_dispatch! && check_dispatch_recipient!
        @dispatch.update!(delivered_at:)
      in {RecordType: "SubscriptionChange", ChangedAt: suppressed_at, SuppressSending: true, SuppressionReason: suppression_reason}
        set_subscriber! && set_dispatch && set_subscription
        reason = suppression_reason.underscore
        @subscriber.suppress!(reason:)
        @dispatch&.suppress!(reason:)
        @subscription&.suppress!(reason:)
      in {RecordType: "SubscriptionChange", SuppressSending: false}
        set_subscriber! && set_dispatch && set_subscription
        @subscriber.unsuppress!
        @dispatch&.unsuppress!
        @subscription&.unsuppress!
      end

      head :ok
    end

    private

    # Without a configured secret, every request is refused
    def verify_webhook
      secret = Missive.config.webhooks_secret
      secret_header = request.headers["HTTP_X_POSTMARK_SECRET"].to_s

      return if secret.present? && ActiveSupport::SecurityUtils.secure_compare(secret_header, secret)

      render plain: "Cannot verify webhook", status: :unauthorized
    end

    def set_payload
      @payload = JSON.parse(request.body.read).with_indifferent_access
    end

    # Bulk sends return no message ID per recipient: the first event about a
    # dispatch finds it as the subscriber's latest dispatch without one, and
    # records the ID for the next events
    def set_dispatch
      message_id = @payload["MessageID"].presence
      return @dispatch = nil if message_id.nil?

      @dispatch = Dispatch.includes(:subscriber, :list).find_by(postmark_message_id: message_id) ||
        dispatch_without_message_id
      @dispatch&.update!(postmark_message_id: message_id) if @dispatch&.postmark_message_id.nil?
      @dispatch
    end

    # Events about a send to the preview list are ignored, so that tests don't
    # count in the stats. set_dispatch still records their message ID, so
    # that their next events don't fall back to another dispatch.
    def set_dispatch!
      dispatch = set_dispatch
      raise ActiveRecord::RecordNotFound.new("Couldn't find Missive::Dispatch", Dispatch.name) if dispatch.nil? || dispatch.list.preview_list?

      dispatch
    end

    def dispatch_without_message_id
      return if @subscriber.nil?

      # An unsent dispatch can't be the one, nor one from another stream
      # (e.g. a transactional email)
      dispatches = @subscriber.dispatches.includes(:subscriber, :list)
        .where(postmark_message_id: nil).where.not(sent_at: nil)
      dispatches = dispatches.where(postmark_message_stream_id: @payload["MessageStream"]) if @payload["MessageStream"].present?
      dispatches.order(sent_at: :desc, id: :desc).first
    end

    def set_subscriber!
      @subscriber = Subscriber.find_by!(email: @payload["Recipient"])
    end

    def set_subscription
      return if @dispatch.nil?

      list = @dispatch.list
      @subscription = Subscription.find_by(list:, subscriber: @subscriber)
    end

    def check_dispatch_recipient!
      return unless @dispatch.subscriber != @subscriber

      raise RecipientNotMatching,
        "Dispatch subscriber #{@dispatch.subscriber.email} does not match payload recipient #{@payload["Recipient"]}"
    end

    def handle_bad_request(e)
      render plain: e.message, status: :bad_request
    end

    # Postmark retries any answer but 2xx, and its test payloads reference
    # unknown records: an event about one is ignored, not an error
    def handle_not_found(e)
      logger.info("Missive webhook ignored: #{e.model} not found")
      head :ok
    end

    def handle_no_matching_pattern
      render plain: "Webhook payload not supported", status: :unprocessable_entity
    end
  end
end
