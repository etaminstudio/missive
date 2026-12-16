module Missive
  # The actions of an unsubscribe link, from one list: only the subscription
  # is suppressed, the subscriber and their other lists stay as they are.
  #
  # Included in Missive::UnsubscribesController (/missive/u/:token). An app
  # can include it in its own controller, for its own route, layout and
  # session, and override the private methods below to answer its own way.
  module Unsubscribing
    extend ActiveSupport::Concern

    included do
      # One-click unsubscribes (RFC 8058) come straight from mail clients,
      # without a CSRF token
      skip_forgery_protection only: :create

      before_action :set_unsubscribe_subscription, only: %i[show create]
    end

    # A confirm page: mail scanners open every link of an email, so a GET
    # never unsubscribes
    def show
      render_unsubscribe_page(@subscription, request.fullpath)
    end

    def create
      unless Missive.config.unsubscribe_kept_suppressions.include?(@subscription.suppression_reason)
        @subscription.suppress!(reason: :manual_suppression)
        unsubscribed_dispatch&.suppress!(reason: :manual_suppression)
      end

      # One-click: a request from a mail client, expecting a bare 2xx
      return head :no_content if params["List-Unsubscribe"] == "One-Click"

      after_unsubscribe(@subscription)
    end

    private

    # The confirm page, whose form must POST to form_url
    def render_unsubscribe_page(subscription, form_url)
      render "missive/unsubscribes/show", locals: {subscription:, form_url:}
    end

    # The answer once unsubscribed from the page
    def after_unsubscribe(subscription)
      render "missive/unsubscribes/create", locals: {subscription:}
    end

    # The answer to an invalid link, or to the link of a destroyed subscription
    def invalid_unsubscribe_link
      render "missive/unsubscribes/invalid", status: :not_found
    end

    # The ID of the message the link came from, counted in its stats
    def unsubscribe_message_id
      params[:message_id].presence if params[:message_id].is_a?(String)
    end

    # The dispatch of the message in the link, unless already suppressed; for
    # a link without a message, or one the subscriber never received, the
    # latest dispatch of the list to this subscriber
    def unsubscribed_dispatch
      dispatches = Dispatch.joins(:message)
        .where(subscriber_id: @subscription.subscriber_id, message: {list_id: @subscription.list_id})
        .where.not(sent_at: nil)
      linked = dispatches.find_by(message_id: unsubscribe_message_id) if unsubscribe_message_id
      return (linked unless linked.suppressed?) if linked

      dispatches.not_suppressed.order(sent_at: :desc).first
    end

    # A destroyed subscription makes its tokens invalid
    def set_unsubscribe_subscription
      @subscription = Subscription.find_by_token_for(:unsubscribe, params[:token].to_s)
      invalid_unsubscribe_link if @subscription.nil?
    end
  end
end
