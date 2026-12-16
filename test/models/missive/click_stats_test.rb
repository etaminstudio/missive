require "test_helper"

module Missive
  class ClickStatsTest < ActiveSupport::TestCase
    setup do
      @message = missive_messages(:second_newsletter)
      @sent_at = Time.zone.parse("2026-03-10 09:00")
      @links = %w[a b c].each_with_index.map do |path, index|
        Link.create!(message: @message, url: "https://example.com/#{path}", position: index + 1)
      end
      @john = missive_subscribers(:john)
      @jenny = missive_subscribers(:jenny)
      [@john, @jenny].each do |subscriber|
        Dispatch.create!(message: @message, subscriber:, sender: @message.sender, sent_at: @sent_at, delivered_at: @sent_at)
      end
    end

    test "count human clicks and distinct clickers per link, in email order" do
      click(@links[0], @john, at: @sent_at + 1.hour)
      click(@links[0], @john, at: @sent_at + 2.hours)
      click(@links[0], @jenny, at: @sent_at + 3.hours)
      click(@links[1], @jenny, at: @sent_at + 4.hours)

      assert_equal @links, stats.rows.map(&:link)
      assert_equal [3, 2, 0], counts(@links[0])
      assert_equal [1, 1, 0], counts(@links[1])
      assert_equal 2, stats.clickers_count
    end

    test "set self-declared crawlers apart" do
      click(@links[0], @john, at: @sent_at + 1.hour, crawler: true)

      assert_equal [0, 0, 1], counts(@links[0])
    end

    test "set apart a recipient opening several links within seconds" do
      @links.each_with_index { |link, index| click(link, @john, at: @sent_at + 1.hour + index.seconds) }

      assert_equal [1, 1, 1], stats.rows.map(&:automated)
      assert_equal 0, stats.clickers_count
    end

    test "keep a person opening two links in a row" do
      click(@links[0], @john, at: @sent_at + 1.hour)
      click(@links[1], @john, at: @sent_at + 1.hour + 3.seconds)

      assert_equal [1, 1], stats.rows.first(2).map(&:clicks)
    end

    test "set apart clicks right after the delivery" do
      click(@links[0], @john, at: @sent_at + 5.seconds)

      assert_equal [0, 0, 1], counts(@links[0])
    end

    test "count clicks without a known recipient, but not as clickers" do
      click(@links[0], nil, at: @sent_at + 1.hour)

      assert_equal [1, 0, 0], counts(@links[0])
    end

    test "read the counters once consolidated" do
      @links[0].update!(clicks_count: 7, clickers_count: 4, automated_clicks_count: 2, consolidated_at: Time.current)
      @message.dispatches.find_by!(subscriber: @john).update!(clicked_at: @sent_at + 1.hour)

      assert_equal [7, 4, 2], counts(@links[0])
      assert_equal 1, stats.clickers_count
    end

    private

    def stats = @stats ||= ClickStats.new(@message)

    def counts(link)
      row = stats.rows.find { |candidate| candidate.link == link }
      [row.clicks, row.clickers, row.automated]
    end

    def click(link, subscriber, at:, crawler: false)
      dispatch = @message.dispatches.find_by(subscriber:) if subscriber
      link.clicks.create!(dispatch:, clicked_at: at, crawler:)
    end
  end
end
