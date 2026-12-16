require "test_helper"

module Missive
  class LinkTest < ActiveSupport::TestCase
    setup do
      @message = missive_messages(:second_newsletter)
    end

    test "register a URL and return its redirect, the recipient left to Postmark" do
      redirect = Link.track(@message, "https://example.com/shows")

      link = Link.sole
      assert_equal ["https://example.com/shows", 1], [link.url, link.position]
      assert_equal "http://example.com/missive/c/#{link.token}/{{{recipient_token}}}", redirect
    end

    test "register each distinct URL once, in order of first appearance" do
      %w[https://example.com/a https://example.com/b https://example.com/a].each { |url| Link.track(@message, url) }

      assert_equal [["https://example.com/a", 1], ["https://example.com/b", 2]], Link.ordered.pluck(:url, :position)
    end
  end
end
