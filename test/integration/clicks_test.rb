require "test_helper"

module Missive
  class ClicksTest < ActionDispatch::IntegrationTest
    FIREFOX = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:156.0) Gecko/20100101 Firefox/156.0"
    GOOGLEBOT = "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)"

    setup do
      @subscriber = missive_subscribers(:john)
      @message = missive_messages(:second_newsletter)
      @dispatch = Dispatch.create!(message: @message, subscriber: @subscriber, sender: @message.sender, sent_at: 1.day.ago)
      @link = Link.create!(message: @message, position: 1, url: "https://example.com/shows?utm_source=newsletter")
    end

    test "redirect to the link's URL, query included" do
      click

      assert_redirected_to "https://example.com/shows?utm_source=newsletter"
    end

    test "record the click for the recipient, with their network only" do
      click

      click = @link.clicks.sole
      assert_equal [@dispatch, FIREFOX, "203.0.113.0/24", false], [click.dispatch, click.user_agent, click.ip_network, click.crawler]
    end

    test "count a click without the recipient segment, without a recipient" do
      get "/missive/c/#{@link.token}", headers: {"User-Agent" => FIREFOX}

      assert_redirected_to @link.url
      assert_nil @link.clicks.sole.dispatch
    end

    test "ignore a recipient token in the query string" do
      get "/missive/c/#{@link.token}", params: {recipient_token: RecipientToken.generate(@subscriber.id)}, headers: {"User-Agent" => FIREFOX}

      assert_nil @link.clicks.sole.dispatch
    end

    test "count a click with a tampered recipient token, without a recipient" do
      digest = RecipientToken.generate(@subscriber.id).split("-").last
      click(recipient_token: "#{@subscriber.id + 1}-#{digest}")

      assert_nil @link.clicks.sole.dispatch
    end

    test "tie no recipient to the token of someone who didn't receive the message" do
      click(recipient_token: RecipientToken.generate(missive_subscribers(:jenny).id))

      assert_nil @link.clicks.sole.dispatch
    end

    test "set the dispatch's clicked_at to the first click" do
      click

      assert_in_delta Time.current, @dispatch.reload.clicked_at, 1.second
    end

    test "leave clicked_at empty for a crawler, and flag its click" do
      click(user_agent: GOOGLEBOT)

      assert_nil @dispatch.reload.clicked_at
      assert @link.clicks.sole.crawler
    end

    test "clear clicked_at again when the next clicks reveal a scanner opening every link" do
      others = %w[b c].map.with_index(2) { |path, position| Link.create!(message: @message, position:, url: "https://example.com/#{path}") }

      click
      assert @dispatch.reload.clicked_at

      others.each { |other| click(token: other.token) }
      assert_nil @dispatch.reload.clicked_at
    end

    test "don't count HEAD probes" do
      click(method: :head)

      assert_empty @link.clicks
    end

    test "send an unknown token home, never to an arbitrary URL" do
      click(token: "unknown")

      assert_redirected_to "/"
    end

    test "only move the counter of a consolidated link, storing nothing about the reader" do
      @link.update!(clicks_count: 5, consolidated_at: 1.day.ago)

      click
      click(user_agent: GOOGLEBOT)

      assert_equal 6, @link.reload.clicks_count
      assert_empty @link.clicks
    end

    private

    def click(token: @link.token, recipient_token: RecipientToken.generate(@subscriber.id), user_agent: FIREFOX, method: :get)
      send(method, "/missive/c/#{token}/#{recipient_token}", headers: {"User-Agent" => user_agent, "REMOTE_ADDR" => "203.0.113.57"})
    end
  end
end
