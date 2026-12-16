module Missive
  class Subscription < ApplicationRecord
    include Suppressible

    belongs_to :subscriber
    belongs_to :list, counter_cache: :subscriptions_count

    # For the unsubscribe link of each message. It never expires, so that the
    # link still works from an old email.
    generates_token_for :unsubscribe

    validates :list, uniqueness: {scope: :subscriber,
                                  message: "should be subscribed once per subscriber"}
  end
end
