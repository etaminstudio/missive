require "test_helper"

module Missive
  class ImportSubscribersTest < ActiveSupport::TestCase
    setup do
      @list = missive_lists(:pristine)
    end

    # A column added by a test is rolled back with its transaction: forget it
    def after_teardown
      super
      Subscriber.reset_column_information
    end

    test "create the new subscribers and subscribe every row" do
      result = nil

      assert_difference -> { Subscriber.count } => 1, -> { @list.subscriptions.count } => 2 do
        result = import_csv("email\nalice@example.com\njohn@example.com\n")
      end

      assert result.ok?
      assert_equal [2, 2, 0, 0], [result.read, result.created, result.existing, result.skipped]
      assert_equal 2, @list.reload.subscriptions_count
      assert_equal @list.subscriptions.pluck(:subscriber_id).sort, result.subscriber_ids.sort
    end

    test "is idempotent" do
      import_csv("email\nalice@example.com\n")

      result = nil
      assert_no_difference -> { Subscriber.count }, -> { @list.subscriptions.count } do
        result = import_csv("email\nalice@example.com\n")
      end
      assert_equal [1, 0, 1], [result.read, result.created, result.existing]
      assert_empty result.subscriber_ids
    end

    test "read commas or semicolons" do
      assert import_csv("email,user_id\nalice@example.com,\n").ok?
      assert import_csv("email;user_id\nbob@example.com;\n").ok?
      assert_equal 2, @list.subscriptions.count
    end

    test "count in-file duplicates once, and match addresses whatever their case" do
      result = import_csv("email\nJOHN@example.com\nnew@example.com\nNEW@Example.com\n")

      assert_equal [3, 2, 1], [result.read, result.created, result.existing]
      assert_equal 1, Subscriber.where(email: "john@example.com").count
      assert Subscriber.exists?(email: "new@example.com")
    end

    test "skip rows without an email, and reject invalid addresses" do
      result = import_csv("email\n\nalice@example.com\nbroken@ai\n")

      assert_equal [3, 1, 1], [result.read, result.created, result.skipped]
      assert_equal ["broken@ai"], result.rejected
    end

    test "tolerate a leading byte order mark" do
      assert import_csv("\u{FEFF}email\nalice@example.com\n").ok?
    end

    test "import the other columns named after a subscriber column, for new subscribers" do
      Subscriber.connection.add_column :missive_subscribers, :first_name, :string
      Subscriber.reset_column_information

      import_csv("email;first_name;user_id;nickname\nalice@example.com;Alice;1;Al\njohn@example.com;Johnny;;\n")

      assert_equal "Alice", Subscriber.find_by!(email: "alice@example.com").first_name
      assert_nil Subscriber.find_by!(email: "alice@example.com").user_id
      assert_nil missive_subscribers(:john).reload.first_name
    end

    test "refuse a file whose first column isn't email, importing nothing" do
      result = nil

      assert_no_difference -> { Subscriber.count } do
        result = import_csv("mail;name\nalice@example.com;Alice\n")
      end
      assert_not result.ok?
      assert_equal "The first column must be email.", result.error
    end

    test "refuse a malformed file" do
      result = import_csv("email\n\"alice@example.com\n")

      assert_not result.ok?
      assert_match(/\AUnreadable CSV file: /, result.error)
    end

    test "subscribe pasted addresses, one per line" do
      result = Missive::ImportSubscribers.call(@list, addresses: "  alice@example.com\n\nBOB@Example.com  \njohn@example.com\nalice.example.com\n")

      assert result.ok?
      assert_equal [4, 3, 0, 0], [result.read, result.created, result.existing, result.skipped]
      assert_equal ["alice.example.com"], result.rejected
      assert_equal %w[alice@example.com bob@example.com john@example.com], @list.subscribers.order(:email).pluck(:email)
    end

    private

    def import_csv(csv) = Missive::ImportSubscribers.call(@list, csv:)
  end
end
