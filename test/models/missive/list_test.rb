require "test_helper"

module Missive
  class ListTest < ActiveSupport::TestCase
    test "is invalid without a name" do
      list = missive_lists(:pristine)
      list.name = nil
      assert_not list.valid?
    end

    test "belongs to a sender" do
      dispatch = missive_lists(:newsletter)
      assert_equal missive_senders(:david), dispatch.sender
    end

    test "has many messages" do
      list = missive_lists(:newsletter)
      assert_equal 2, list.messages.count
      assert list.messages.first.is_a?(Missive::Message)
    end

    test "has a messages counter cache" do
      list = missive_lists(:newsletter)
      assert_equal 2, list.messages_count
      list.messages.create!(sender: list.sender, subject: "Hello, world!")
      assert_equal 3, list.reload.messages_count
      list.messages.last.destroy!
      assert_equal 2, list.reload.messages_count
    end

    test "has many subscriptions" do
      list = missive_lists(:newsletter)
      assert_equal 2, list.subscriptions.count
      assert list.subscriptions.first.is_a?(Missive::Subscription)
    end

    test "has many subscribers" do
      list = missive_lists(:newsletter)
      assert_equal 2, list.subscribers.count
      assert list.subscribers.first.is_a?(Missive::Subscriber)
    end

    test "has a subscriptions counter cache" do
      list = missive_lists(:newsletter)
      assert_equal 2, list.subscriptions_count
      list.subscriptions.create!(subscriber: missive_subscribers(:jenny))
      assert_equal 3, list.reload.subscriptions_count
      list.subscriptions.last.destroy!
      assert_equal 2, list.reload.subscriptions_count
      list.subscribers << missive_subscribers(:jenny)
      assert_equal 3, list.reload.subscriptions_count
    end

    test "is private by default" do
      list = List.new(name: "Another list", sender: missive_senders(:david))

      assert list.visibility_private?
    end

    test "refuses a duplicate name" do
      list = List.new(name: missive_lists(:newsletter).name, sender: missive_senders(:david))

      assert_not list.valid?
      assert list.errors[:name].any?
    end

    test "has at most one default list" do
      missive_lists(:newsletter).update!(default_list: true)
      missive_lists(:pristine).update!(default_list: true)

      assert_equal missive_lists(:pristine), List.default
      assert_not missive_lists(:newsletter).reload.default_list?
    end

    test "has at most one preview list" do
      missive_lists(:newsletter).update!(preview_list: true)
      missive_lists(:pristine).update!(preview_list: true)

      assert_equal missive_lists(:pristine), List.preview
      assert_not missive_lists(:newsletter).reload.preview_list?
    end

    test "enforces a single default list in the database" do
      missive_lists(:newsletter).update!(default_list: true)

      assert_raises(ActiveRecord::RecordNotUnique) do
        List.where(id: missive_lists(:pristine)).update_all(default_list: true)
      end
    end

    test "adds the description to its full name" do
      list = missive_lists(:newsletter)

      assert_equal "My Newsletter", list.full_name
      list.description = "every week"
      assert_equal "My Newsletter (every week)", list.full_name
    end

    test "orders the default list first, then public and private lists by name" do
      missive_lists(:pristine).update!(default_list: true)
      public_list = List.create!(name: "B public", visibility: :public, sender: missive_senders(:david))
      private_list = List.create!(name: "A private", sender: missive_senders(:david))

      assert_equal [missive_lists(:pristine), public_list, private_list, missive_lists(:newsletter)], List.ordered.to_a
    end

    test "is shown by its name" do
      assert_equal "My Newsletter", missive_lists(:newsletter).to_s
    end
  end
end
