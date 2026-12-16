require "test_helper"

module Missive
  class ConsolidateClicksTest < ActiveSupport::TestCase
    setup do
      @message = missive_messages(:second_newsletter)
      @sent_at = 31.days.ago
      @message.update!(sent_at: @sent_at)
      @link = Link.create!(message: @message, url: "https://example.com/a", position: 1)
      @dispatch = Dispatch.create!(message: @message, subscriber: missive_subscribers(:john), sender: @message.sender, sent_at: @sent_at)
      @link.clicks.create!(dispatch: @dispatch, clicked_at: @sent_at + 2.hours)
      @link.clicks.create!(dispatch: @dispatch, clicked_at: @sent_at + 1.hour)
      @link.clicks.create!(dispatch: nil, clicked_at: @sent_at + 3.hours, crawler: true)
    end

    test "keep the counts on the link and delete the raw clicks" do
      ConsolidateClicks.call(@message)

      @link.reload
      assert_equal [2, 1, 1], [@link.clicks_count, @link.clickers_count, @link.automated_clicks_count]
      assert @link.consolidated?
      assert_equal 0, Click.count
    end

    test "set each clicker's dispatch to their first click" do
      ConsolidateClicks.call(@message)

      assert_in_delta @sent_at + 1.hour, @dispatch.reload.clicked_at, 1.second
    end

    test "leave a clicked_at already right untouched" do
      @dispatch.update!(clicked_at: @sent_at + 1.hour)

      assert_no_changes -> { @dispatch.reload.updated_at } do
        ConsolidateClicks.call(@message)
      end
    end

    test "leave the stats unchanged" do
      before = ClickStats.new(@message).rows.map { |row| [row.clicks, row.clickers, row.automated] }

      ConsolidateClicks.call(@message)

      assert_equal before, ClickStats.new(@message).rows.map { |row| [row.clicks, row.clickers, row.automated] }
    end

    test "do nothing the second time" do
      ConsolidateClicks.call(@message)

      assert_no_changes -> { @link.reload.attributes } do
        ConsolidateClicks.call(@message)
      end
    end

    test "list the messages due: sent over click_retention ago, with raw clicks" do
      assert_equal [@message], ConsolidateClicks.due.to_a

      @message.update!(sent_at: 29.days.ago)
      assert_empty ConsolidateClicks.due

      @message.update!(sent_at: @sent_at)
      ConsolidateClicks.call(@message)
      assert_empty ConsolidateClicks.due
    end

    test "count a click recorded on a link while it was being consolidated, then delete it" do
      ConsolidateClicks.call(@message)
      # A click on the link loaded just before its consolidation
      @link.clicks.create!(dispatch: @dispatch, clicked_at: Time.current)
      @link.clicks.create!(dispatch: nil, clicked_at: Time.current, crawler: true)

      assert_equal [@message], ConsolidateClicks.due.to_a
      ConsolidateClicks.call(@message)

      @link.reload
      assert_equal [3, 1, 2], [@link.clicks_count, @link.clickers_count, @link.automated_clicks_count]
      assert_equal 0, Click.count
      assert_empty ConsolidateClicks.due
    end

    test "consolidate the messages due from the job" do
      ConsolidateClicksJob.perform_now

      assert @link.reload.consolidated?
    end
  end
end
