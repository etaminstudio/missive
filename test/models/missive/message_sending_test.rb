require "test_helper"

module Missive
  class MessageSendingTest < ActiveSupport::TestCase
    # Records the bulk calls in place of Postmark
    class FakeStamp
      attr_reader :calls

      def initialize(&refuse)
        @calls = []
        @refuse = refuse
      end

      def deliver_message_in_bulk(mail, recipients)
        raise ::Postmark::InvalidEmailRequestError if @refuse&.call(recipients)

        @calls << [mail, recipients]
        {id: "bulk-1", status: "Accepted"}
      end

      def recipients = calls.flat_map(&:last)
    end

    setup do
      @list = missive_lists(:pristine)
      @message = @list.messages.create!(subject: "Hello", sender: missive_senders(:david), postmark_message_stream_id: "broadcast")
      @reachable = subscribe("reachable@example.com")
      subscribe("muted@example.com").subscriptions.sole.suppress!(reason: :manual_suppression)
      @mail = Mail.new(subject: "Hello", from: "sender@example.com")
      @stamp = FakeStamp.new
    end

    teardown do
      Missive.instance_variable_set(:@config, nil)
    end

    test "send a mail to the reachable subscribers of the list, one dispatch each" do
      @message.send!(@mail, stamp: @stamp)

      assert_equal ["reachable@example.com"], @stamp.recipients.map { |entry| entry["To"] }
      dispatch = @message.dispatches.sole
      assert_equal @reachable, dispatch.subscriber
      assert dispatch.sent?
      assert_nil dispatch.postmark_message_id
      assert_equal "broadcast", dispatch.postmark_message_stream_id
    end

    test "send each variant to its own subscribers" do
      member = subscribe("member@example.com")
      member_mail = Mail.new(subject: "Hello member", from: "sender@example.com")

      @message.send!([[@mail, [@reachable.id]], [member_mail, [member.id]]], stamp: @stamp)

      sent = @stamp.calls.map { |mail, recipients| [mail, recipients.map { |entry| entry["To"] }] }
      assert_equal [[@mail, ["reachable@example.com"]], [member_mail, ["member@example.com"]]], sent
      assert_equal [@reachable, member].sort_by(&:id), @message.dispatches.map(&:subscriber).sort_by(&:id)
    end

    test "send in chunks" do
      stub_const(:SEND_CHUNK_SIZE, 1) do
        subscribe("other@example.com")

        @message.send!(@mail, stamp: @stamp)
      end

      assert_equal 2, @stamp.calls.size
    end

    test "mark the message and the list as sent, and count the dispatches" do
      @message.send!(@mail, stamp: @stamp)

      assert @message.reload.sent?
      assert_equal 1, @message.dispatches_count
      assert_equal @message.sent_at, @list.reload.last_message_sent_at
    end

    test "refuse to send twice" do
      @message.send!(@mail, stamp: @stamp)

      assert_raises(Message::AlreadySentError) { @message.send!(@mail, stamp: @stamp) }
      assert_equal 1, @stamp.calls.size
    end

    test "give each recipient an unsubscribe link, in the template model and the headers (RFC 8058)" do
      @message.send!(@mail, stamp: @stamp)

      entry = @stamp.recipients.sole
      url = entry.dig("TemplateModel", "unsubscribe_url")
      assert_equal @reachable.subscriptions.sole, Subscription.find_by_token_for(:unsubscribe, CGI.unescape(url.split("/")[-2]))
      assert url.end_with?("/#{@message.id}")
      assert_equal [
        {"Name" => "List-Unsubscribe", "Value" => "<#{url}>"},
        {"Name" => "List-Unsubscribe-Post", "Value" => "List-Unsubscribe=One-Click"}
      ], entry["Headers"]
    end

    test "add the app's variables to each recipient's template model" do
      Missive.configure do |config|
        config.recipient_variables = ->(subscription, message) { {"greeting" => "Hi #{subscription.subscriber.email} (#{message.subject})"} }
      end

      @message.send!(@mail, stamp: @stamp)

      assert_equal "Hi reachable@example.com (Hello)", @stamp.recipients.sole.dig("TemplateModel", "greeting")
      assert @stamp.recipients.sole.dig("TemplateModel", "unsubscribe_url")
    end

    test "quarantine an address Postmark would refuse, instead of sending to it" do
      invalid = Subscriber.new(email: "broken@ai").tap { |subscriber| subscriber.save!(validate: false) }
      @list.subscriptions.create!(subscriber: invalid)

      @message.send!(@mail, stamp: @stamp)

      assert_equal ["reachable@example.com"], @stamp.recipients.map { |entry| entry["To"] }
      assert_equal "invalid_email", invalid.reload.suppression_reason
      assert_equal [@reachable], @message.dispatches.map(&:subscriber)
    end

    test "send one by one when Postmark refuses a chunk, quarantining the refused address" do
      sneaky = subscribe("sneaky@example.com")
      stamp = FakeStamp.new { |recipients| recipients.size > 1 || recipients.first["To"] == "sneaky@example.com" }

      @message.send!(@mail, stamp:)

      assert_equal [@reachable], @message.dispatches.map(&:subscriber)
      assert_equal "invalid_email", sneaky.reload.suppression_reason
      assert @message.reload.sent?
    end

    private

    def subscribe(email)
      Subscriber.create!(email:).tap { |subscriber| @list.subscriptions.create!(subscriber:) }
    end

    def stub_const(name, value)
      original = Sendable.const_get(name)
      Sendable.send(:remove_const, name)
      Sendable.const_set(name, value)
      yield
    ensure
      Sendable.send(:remove_const, name)
      Sendable.const_set(name, original)
    end
  end
end
