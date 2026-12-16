require "test_helper"

module Missive
  class AutomatedClicksTest < ActiveSupport::TestCase
    setup do
      @at = Time.zone.parse("2026-03-10 10:00")
    end

    teardown do
      Missive.instance_variable_set(:@config, nil)
    end

    test "keep a person's clicks" do
      assert_empty AutomatedClicks.of([click(1, 0), click(2, 3), click(1, 600)])
    end

    test "flag crawlers" do
      crawler = click(1, 0, crawler: true)

      assert_equal [crawler], AutomatedClicks.of([crawler, click(2, 60)])
    end

    test "flag a burst across several links, and only that burst" do
      burst = [click(1, 0), click(2, 2), click(3, 4)]

      assert_equal burst, AutomatedClicks.of([click(1, 3600), *burst])
    end

    test "flag the clicks right after the delivery" do
      early = click(1, 5)

      assert_equal [early], AutomatedClicks.of([early, click(1, 600)], delivered_at: @at)
    end

    test "only apply the crawler flag to clicks without a known recipient" do
      anonymous = [click(1, 0, dispatch_id: nil), click(2, 1, dispatch_id: nil), click(3, 2, dispatch_id: nil)]

      assert_empty AutomatedClicks.of(anonymous)
    end

    test "follow the thresholds of the settings" do
      Missive.configure do |config|
        config.click_burst_links = 2
        config.click_delivery_window = 1.second
      end

      assert_equal 2, AutomatedClicks.of([click(1, 5), click(2, 6)], delivered_at: @at).size
      assert_empty AutomatedClicks.of([click(1, 5)], delivered_at: @at)
    end

    private

    def click(link_id, seconds, dispatch_id: 1, crawler: false)
      Click.new(link_id:, dispatch_id:, clicked_at: @at + seconds, crawler:)
    end
  end
end
