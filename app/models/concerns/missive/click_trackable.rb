module Missive
  # Click tracking of a message's links: send!(mail, track_clicks: true)
  # replaces each http(s) link of the mail with the redirect of its Link
  module ClickTrackable
    extend ActiveSupport::Concern

    # The http(s) hrefs of the HTML part's anchors (HTML-escaped), and the
    # bare URLs of the text part
    TRACKED_HREF = %r{(<a\s(?:[^>]*?\s)?href=")(https?://[^"]+)(")}i
    TRACKED_TEXT_URL = %r{https?://[^\s<>"]+}
    # Punctuation that ends a sentence rather than a URL of the text part
    TRAILING_PUNCTUATION = /[.,;:!?)\]'*]+\z/
    # Stands for the token when building the URLs left untracked
    URL_TOKEN = "MISSIVETOKEN"

    included do
      has_many :links, dependent: :destroy
    end

    private

    # Registers the links in order of appearance, HTML first. A regex rather
    # than an HTML parser: the markup isn't re-serialized, so the Postmark
    # {{{placeholders}}} and the entities stay as they are. Works on the
    # parts of a multipart mail, or on the body of a single-part one.
    def track_links(mail)
      html = mail.multipart? ? mail.html_part : (mail if mail.mime_type == "text/html")
      text = mail.multipart? ? mail.text_part : (mail if mail.mime_type.in?([nil, "text/plain"]))

      html.body = track_html_links(html.body.decoded) if html
      text.body = track_text_links(text.body.decoded) if text
    end

    def track_html_links(html)
      html.gsub(TRACKED_HREF) do |match|
        before, url, after = Regexp.last_match.captures
        url = CGI.unescapeHTML(url)
        next match unless trackable?(url)

        "#{before}#{ERB::Util.html_escape(Link.track(self, url))}#{after}"
      end
    end

    def track_text_links(text)
      text.gsub(TRACKED_TEXT_URL) do |match|
        punctuation = match[TRAILING_PUNCTUATION].to_s
        url = match.delete_suffix(punctuation)
        # A closing parenthesis belongs to the URL when the URL opened one
        if punctuation.start_with?(")") && url.count("(") > url.count(")")
          url += ")"
          punctuation = punctuation.delete_prefix(")")
        end
        trackable?(url) ? "#{Link.track(self, url)}#{punctuation}" : match
      end
    end

    # Left as they are:
    # - unsubscribe links: an unsubscribe is no click to count, and the link
    #   must work even if the redirect doesn't. The usual one is the
    #   {{{unsubscribe_url}}} placeholder, never matched;
    # - URLs with a {{placeholder}}: Postmark fills it in the mail, but not in
    #   the redirect's stored target;
    # - redirects already, when a mail is tracked again.
    def trackable?(url)
      !url.include?("{{") && untracked_prefixes.none? { |prefix| url.start_with?(prefix) }
    end

    # The unsubscribe and redirect URLs up to their token, host included
    def untracked_prefixes
      @untracked_prefixes ||= [Missive.unsubscribe_url(URL_TOKEN, nil), Missive.url(:click, URL_TOKEN)]
        .filter_map { |url| url.split(URL_TOKEN).first if url.include?(URL_TOKEN) }
        .reject(&:empty?)
    end
  end
end
