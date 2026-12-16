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

    test "builds the URL of its unsubscribe link" do
      subscription = missive_subscriptions(:john_newsletter)
      message = missive_messages(:first_newsletter)

      url = subscription.unsubscribe_url(message:)

      assert_match %r{\Ahttp://example.com/missive/u/[^/]+/#{message.id}\z}, url
      token = url.split("/")[-2]
      assert_equal subscription, Subscription.find_by_token_for(:unsubscribe, token)
    end
    test "builds the unsubscribe URL of an app's own route" do
      Missive.configure { |config| config.unsubscribe_url = ->(token, message_id) { "https://app.example/u/#{token}?m=#{message_id}" } }
      subscription = missive_subscriptions(:john_newsletter)

      url = subscription.unsubscribe_url(message: missive_messages(:first_newsletter))

      token = url[%r{/u/([^?]+)}, 1]
      assert_equal subscription, Subscription.find_by_token_for(:unsubscribe, token)
      assert url.end_with?("?m=#{missive_messages(:first_newsletter).id}")
    ensure
      Missive.instance_variable_set(:@config, nil)
    end
  end
end
