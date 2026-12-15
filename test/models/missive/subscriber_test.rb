require "test_helper"

module Missive
  class SubscriberTest < ActiveSupport::TestCase
    test "belongs to a user" do
      email = "test@example.com"
      user = ::User.create!(email:)
      subscriber = Subscriber.create!(email:, user:)
      assert_equal user, subscriber.user
      assert_equal user.missive_subscriber, subscriber
    end

    test "has many dispatches" do
      subscriber = missive_subscribers(:john)
      assert_equal 1, subscriber.dispatches.count
      assert subscriber.dispatches.first.is_a?(Missive::Dispatch)
    end

    test "has many subscriptions" do
      subscriber = missive_subscribers(:john)
      assert_equal 1, subscriber.subscriptions.count
      assert subscriber.subscriptions.first.is_a?(Missive::Subscription)
    end

    test "has many lists" do
      subscriber = missive_subscribers(:john)
      assert_equal 1, subscriber.lists.count
      assert subscriber.lists.first.is_a?(Missive::List)
    end

    test "normalizes the email on write and in queries" do
      subscriber = Subscriber.create!(email: "  Casey@Example.COM ")

      assert_equal "casey@example.com", subscriber.reload.email
      assert_equal subscriber, Subscriber.find_by(email: " CASEY@example.com")
    end

    test "refuses a duplicate email, whatever its case" do
      subscriber = Subscriber.new(email: missive_subscribers(:john).email.upcase)

      assert_not subscriber.valid?
      assert subscriber.errors[:email].any?
    end

    test "enforces email uniqueness in the database, whatever its case" do
      assert_raises(ActiveRecord::RecordNotUnique) do
        Subscriber.new(email: missive_subscribers(:john).email.swapcase).save!(validate: false)
      end
    end

    test "refuses an address that Postmark refuses" do
      subscriber = Subscriber.new(email: "casey@ai")

      assert_not subscriber.valid?
      assert subscriber.errors[:email].any?
    end

    test "lets an existing invalid address be suppressed" do
      subscriber = Subscriber.new(email: "casey@ai")
      subscriber.save!(validate: false)

      subscriber.suppress!(reason: :invalid_email)

      assert subscriber.reload.suppressed?
      assert_equal "invalid_email", subscriber.suppression_reason
    end

    test "has a first and a last name" do
      subscriber = Subscriber.create!(email: "casey@example.com", first_name: "Casey", last_name: "Jones")

      assert_equal ["Casey", "Jones"], [subscriber.first_name, subscriber.last_name]
    end

    test "orders the newest first, ties broken by id" do
      now = Time.current
      twins = Array.new(2) { |i| Subscriber.create!(email: "twin-#{i}@example.com", created_at: now) }

      assert_equal twins.reverse, Subscriber.ordered.where(created_at: now).to_a
    end
  end
end
