require "test_helper"

module Missive
  class SubscriptionTest < ActiveSupport::TestCase
    test "must be unique for subscriber and list" do
      assert_raises(ActiveRecord::RecordInvalid) do
        Subscription.create!(subscriber: missive_subscribers(:john), list: missive_lists(:newsletter))
      end
    end

    test "generates a token to unsubscribe from the list" do
      subscription = missive_subscriptions(:john_newsletter)
      token = subscription.generate_token_for(:unsubscribe)

      assert_equal subscription, Subscription.find_by_token_for(:unsubscribe, token)
    end
  end
end
