module Missive
  # Click tracking of a message's links: send!(mail, track_clicks: true)
  # replaces each http(s) link of the mail with the redirect of its Link
  module ClickTrackable
    extend ActiveSupport::Concern

    # The http(s) hrefs of the HTML part's anchors (HTML-escaped), and the
    # bare URLs of the text part
    TRACKED_HREF = %r{(<a\s(?:[^>]*?\s)?href=")(https?://[^"]+)(")}i
    TRACKED_TEXT_URL = %r{https?://[^\s<>"]+}

    included do
      has_many :links, dependent: :destroy
    end

    private

    # Registers the links in order of appearance, HTML part first. A regex
    # rather than an HTML parser: the markup isn't re-serialized, so the
    # Postmark {{{placeholders}}} and the entities stay as they are.
    def track_links(mail)
      if (html = mail.html_part)
        html.body = html.decoded.gsub(TRACKED_HREF) do |match|
          before, url, after = Regexp.last_match.captures
          url = CGI.unescapeHTML(url)
          next match if unsubscribe_url?(url)

          "#{before}#{ERB::Util.html_escape(Link.track(self, url))}#{after}"
        end
      end
      if (text = mail.text_part)
        text.body = text.decoded.gsub(TRACKED_TEXT_URL) do |url|
          unsubscribe_url?(url) ? url : Link.track(self, url)
        end
      end
    end

    # Unsubscribe links are never redirected: an unsubscribe is no click to
    # count, and the link must work even if the redirect doesn't. The usual
    # one is the {{{unsubscribe_url}}} placeholder, never matched; this also
    # covers a real unsubscribe URL in the body.
    def unsubscribe_url?(url)
      # The path of an unsubscribe link, up to its token
      path = URI.parse(Missive.unsubscribe_url("_", nil)).path
      prefix = path[0..path.index("/_")]
      URI.parse(url).path.to_s.start_with?(prefix)
    rescue URI::InvalidURIError
      false
    end
  end
end
