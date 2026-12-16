require "test_helper"

module Missive
  class MessageClickTrackingTest < ActiveSupport::TestCase
    class FakeStamp
      attr_reader :mail, :recipients

      def deliver_message_in_bulk(mail, recipients)
        @mail = mail
        @recipients = recipients
        {id: "bulk-1", status: "Accepted"}
      end
    end

    setup do
      @list = missive_lists(:pristine)
      @message = @list.messages.create!(subject: "Hello", sender: missive_senders(:david))
      @subscriber = Subscriber.create!(email: "reader@example.com")
      @list.subscriptions.create!(subscriber: @subscriber)
      @mail = Mail.new(subject: "Hello", from: "sender@example.com")
      @mail.html_part = Mail::Part.new(content_type: "text/html; charset=UTF-8", body: <<~HTML)
        <html><body><div class="preheader">Été&nbsp;&zwnj;</div>
        <a class="cta" href="https://example.com/shows?utm_medium=email&amp;utm_source=newsletter">Shows</a>
        <a href="https://video.example.com/channel">Videos</a>
        <a href="https://example.com/shows?utm_medium=email&amp;utm_source=newsletter">Again</a>
        <a href="mailto:contact@example.com">Write</a>
        <a href="{{{unsubscribe_url}}}">Unsubscribe</a>
        <img src="https://example.com/logo.png"></body></html>
      HTML
      @mail.text_part = Mail::Part.new(content_type: "text/plain; charset=UTF-8",
        body: "Shows: https://example.com/shows?utm_medium=email&utm_source=newsletter\nShop: https://shop.example.com/\nUnsubscribe: {{{unsubscribe_url}}}\n")
      @stamp = FakeStamp.new
    end

    test "register each distinct URL once, in order of appearance, HTML part first" do
      send_tracked

      assert_equal [
        ["https://example.com/shows?utm_medium=email&utm_source=newsletter", 1],
        ["https://video.example.com/channel", 2],
        ["https://shop.example.com/", 3]
      ], links.pluck(:url, :position)
    end

    test "point the HTML links to their redirect, leaving everything else as it is" do
      html = send_tracked.html_part.decoded

      cta, videos = links.first(2).map { |link| ERB::Util.html_escape(link.redirect_url) }
      assert_equal [cta, videos, cta, "mailto:contact@example.com", "{{{unsubscribe_url}}}"], html.scan(/href="([^"]+)"/).flatten
      assert_includes html, %(<div class="preheader">Été&nbsp;&zwnj;</div>)
      assert_includes html, %(src="https://example.com/logo.png")
    end

    test "rewrite a link around an image, never the image nor look-alike attributes" do
      @mail.html_part.body = <<~HTML
        <a style="display: inline-block;" href="https://example.com/"><img src="https://example.com/logo.gif" alt=""></a>
        <a data-href="https://example.com/data" href="https://example.com/b">b</a>
      HTML

      html = send_tracked.html_part.decoded

      assert_equal ["https://example.com/", "https://example.com/b"], links.pluck(:url).first(2)
      assert_includes html, %(src="https://example.com/logo.gif")
      assert_includes html, %(data-href="https://example.com/data")
    end

    test "never rewrite an unsubscribe link, placeholder or real URL" do
      unsubscribe = "http://example.com/missive/u/abc123/42"
      @mail.html_part.body = %(<a href="{{{unsubscribe_url}}}">x</a> <a href="#{unsubscribe}">y</a>)
      @mail.text_part.body = "Unsubscribe: {{{unsubscribe_url}}}\nOr: #{unsubscribe}\n"

      sent = send_tracked

      assert_equal %(<a href="{{{unsubscribe_url}}}">x</a> <a href="#{unsubscribe}">y</a>), sent.html_part.decoded
      assert_equal "Unsubscribe: {{{unsubscribe_url}}}\nOr: #{unsubscribe}\n", sent.text_part.decoded
      assert_empty links
    end

    test "never rewrite the unsubscribe link of an app's own route" do
      Missive.configure { |config| config.unsubscribe_url = ->(token, message_id) { "https://app.example/unsubscribe/#{token}/#{message_id}" } }
      @mail.text_part.body = "Or: https://app.example/unsubscribe/abc123/42\n"

      assert_equal "Or: https://app.example/unsubscribe/abc123/42\n", send_tracked.text_part.decoded
    ensure
      Missive.instance_variable_set(:@config, nil)
    end

    test "track the links of an app's unsubscribe route that puts the token in the query string" do
      Missive.configure { |config| config.unsubscribe_url = ->(token, message_id) { "https://app.example/?unsubscribe=#{token}" } }
      @mail.text_part.body = "Shop: https://app.example/shop\nOr: https://app.example/?unsubscribe=abc123\n"

      text = send_tracked.text_part.decoded

      assert_equal "Shop: #{links.find_by!(url: "https://app.example/shop").redirect_url}\nOr: https://app.example/?unsubscribe=abc123\n", text
    ensure
      Missive.instance_variable_set(:@config, nil)
    end

    test "leave a URL with a placeholder alone: Postmark doesn't fill in the redirect's target" do
      @mail.html_part.body = %(<a href="https://example.com/account?email={{{email}}}">Account</a>)
      @mail.text_part.body = "Account: https://example.com/account?email={{{email}}}\n"

      sent = send_tracked

      assert_equal %(<a href="https://example.com/account?email={{{email}}}">Account</a>), sent.html_part.decoded
      assert_equal "Account: https://example.com/account?email={{{email}}}\n", sent.text_part.decoded
      assert_empty links
    end

    test "keep the punctuation after a URL of the text part out of the link" do
      @mail.text_part.body = "Read it (https://example.com/a), then https://example.com/b.\n"

      text = send_tracked.text_part.decoded

      assert_equal ["https://example.com/a", "https://example.com/b"], links.pluck(:url).last(2)
      assert_equal "Read it (#{links.find_by!(url: "https://example.com/a").redirect_url}), then #{links.find_by!(url: "https://example.com/b").redirect_url}.\n", text
    end

    test "track a mail again without wrapping its redirects in redirects" do
      @message.send!(@mail, stamp: @stamp, track_clicks: true)
      before = links.count
      @message.update!(sent_at: nil)

      send_tracked

      assert_equal before, links.count
    end

    test "track the links of a mail with an HTML body only" do
      mail = Mail.new(subject: "Hello", from: "sender@example.com", content_type: "text/html; charset=UTF-8",
        body: %(<a href="https://example.com/only">Only</a>))

      @message.send!(mail, stamp: @stamp, track_clicks: true)

      assert_equal ["https://example.com/only"], links.pluck(:url)
      assert_includes mail.decoded, ERB::Util.html_escape(links.sole.redirect_url)
    end

    test "track the links of a plain text mail" do
      mail = Mail.new(subject: "Hello", from: "sender@example.com", body: "Go: https://example.com/only\n")

      @message.send!(mail, stamp: @stamp, track_clicks: true)

      assert_equal "Go: #{links.sole.redirect_url}\n", mail.body.decoded
    end

    test "point the text part's URLs to their redirect" do
      text = send_tracked.text_part.decoded

      assert_equal "Shows: #{links.first.redirect_url}\nShop: #{links.last.redirect_url}\nUnsubscribe: {{{unsubscribe_url}}}\n", text
    end

    test "give each recipient their token, for the redirects" do
      send_tracked

      assert_equal @subscriber.id, RecipientToken.resolve(@stamp.recipients.sole.dig("TemplateModel", "recipient_token"))
    end

    test "leave the links alone without track_clicks" do
      @message.send!(@mail, stamp: @stamp)

      assert_equal 0, Link.count
      assert_includes @mail.html_part.decoded, %(href="https://video.example.com/channel")
    end

    private

    def links = @message.links.ordered

    def send_tracked
      @message.send!(@mail, stamp: @stamp, track_clicks: true)
      @stamp.mail
    end
  end
end
