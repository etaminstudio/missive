require "test_helper"

module Missive
  class UnsubscribesTest < ActionDispatch::IntegrationTest
    include Engine.routes.url_helpers

    setup do
      @routes = Engine.routes
      @subscription = missive_subscriptions(:john_newsletter)
      @token = @subscription.generate_token_for(:unsubscribe)
    end

    teardown do
      Missive.instance_variable_set(:@config, nil)
    end

    test "show a confirm page, without unsubscribing" do
      get unsubscribe_path(@token)

      assert_response :ok
      assert_match @subscription.list.name, response.body
      assert_not @subscription.reload.suppressed?
    end

    test "keep the message in the confirm page's form" do
      message = missive_messages(:first_newsletter)

      get unsubscribe_path(@token, message.id)

      assert_match %(action="#{unsubscribe_path(@token, message.id)}"), response.body
    end

    test "refuse an invalid link" do
      get unsubscribe_path("tampered")

      assert_response :not_found
    end

    test "refuse the link of a destroyed subscription" do
      @subscription.destroy!

      post unsubscribe_path(@token)

      assert_response :not_found
    end

    test "unsubscribe from this list only" do
      other = Subscription.create!(subscriber: @subscription.subscriber, list: missive_lists(:pristine))

      post unsubscribe_path(@token)

      assert_response :ok
      assert_equal "manual_suppression", @subscription.reload.suppression_reason
      assert_not other.reload.suppressed?
      assert_not @subscription.subscriber.reload.suppressed?
    end

    test "answer a one-click unsubscribe (RFC 8058) with a bare 204" do
      post unsubscribe_path(@token), params: {"List-Unsubscribe" => "One-Click"}

      assert_response :no_content
      assert @subscription.reload.suppressed?
    end

    test "leave a kept suppression as it is" do
      @subscription.suppress!(reason: :hard_bounce)

      post unsubscribe_path(@token)

      assert_equal "hard_bounce", @subscription.reload.suppression_reason
    end

    test "replace a suppression that isn't kept" do
      Missive.configure { |config| config.unsubscribe_kept_suppressions = %w[spam_complaint] }
      @subscription.suppress!(reason: :hard_bounce)

      post unsubscribe_path(@token)

      assert_equal "manual_suppression", @subscription.reload.suppression_reason
    end

    test "count the unsubscribe on the dispatch of the message in the link" do
      dispatch = sent_dispatch
      latest = sent_dispatch(sent_at: 1.hour.ago)

      post unsubscribe_path(@token, dispatch.message_id)

      assert_equal "manual_suppression", dispatch.reload.suppression_reason
      assert_not latest.reload.suppressed?
    end

    test "count the unsubscribe on the latest dispatch of the list without a message in the link" do
      older = sent_dispatch
      latest = sent_dispatch(sent_at: 1.hour.ago)

      post unsubscribe_path(@token)

      assert latest.reload.suppressed?
      assert_not older.reload.suppressed?
    end

    test "count nothing when the unsubscribe changes nothing" do
      dispatch = sent_dispatch
      @subscription.suppress!(reason: :hard_bounce)

      post unsubscribe_path(@token, dispatch.message_id)

      assert_not dispatch.reload.suppressed?
    end

    test "let an app render the confirm page from its own controller" do
      get "/unsubscribe/#{@token}"

      assert_equal "#{@subscription.list.name} /unsubscribe/#{@token}", response.body
    end

    test "let an app answer after unsubscribing" do
      post "/unsubscribe/#{@token}"

      assert_redirected_to "/lists"
      assert_equal @subscription.list.name, flash[:notice]
      assert @subscription.reload.suppressed?
    end

    test "let an app answer an invalid link" do
      get "/unsubscribe/tampered"

      assert_redirected_to "/"
    end

    test "let an app read the message from its own links" do
      dispatch = sent_dispatch
      sent_dispatch(sent_at: 1.hour.ago)

      post "/unsubscribe/#{@token}?message=#{dispatch.message_id}"

      assert dispatch.reload.suppressed?
    end

    private

    # A dispatch of a new message of the subscription's list
    def sent_dispatch(sent_at: 1.day.ago)
      message = @subscription.list.messages.create!(subject: "Issue", sender: missive_senders(:david), sent_at:)
      message.dispatches.create!(subscriber: @subscription.subscriber, sender: missive_senders(:david), sent_at:)
    end
  end
end
