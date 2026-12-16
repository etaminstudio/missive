module Missive
  class Subscription < ApplicationRecord
    include Suppressible

    belongs_to :subscriber
    belongs_to :list, counter_cache: :subscriptions_count

    # For the unsubscribe link of each message. It never expires, so that the
    # link still works from an old email.
    generates_token_for :unsubscribe

    # The full URL of the unsubscribe link, for a message of the list
    def unsubscribe_url(message: nil)
      token = generate_token_for(:unsubscribe)
      return Missive.config.unsubscribe_url.call(token, message&.id) if Missive.config.unsubscribe_url

      Missive.url(:unsubscribe, token, message&.id)
    end

    validates :list, uniqueness: {scope: :subscriber,
                                  message: "should be subscribed once per subscriber"}
  end
end
