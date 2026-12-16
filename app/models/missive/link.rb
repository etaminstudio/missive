module Missive
  # A distinct URL of a sent message. In the email, its href is a short
  # redirect (/missive/c/:token/:recipient_token) that records the click
  # before sending the reader on. Raw clicks are consolidated into the
  # counters after Missive.config.click_retention.
  class Link < ApplicationRecord
    TOKEN_LENGTH = 10

    belongs_to :message
    has_many :clicks, dependent: :delete_all

    scope :ordered, -> { order(:position) }

    validates :url, :position, :token, presence: true

    before_validation { self.token ||= SecureRandom.alphanumeric(TOKEN_LENGTH) }

    # Registers `url` as a link of the message (once per distinct URL, in
    # order of first appearance) and returns the redirect replacing it
    def self.track(message, url)
      link = find_or_create_by!(message:, url:) do |new_link|
        new_link.position = where(message:).count + 1
      end
      link.redirect_url
    end

    # Postmark replaces {{{recipient_token}}} with each recipient's
    # RecipientToken. Appended as is: the route helper would escape it.
    def redirect_url
      "#{Missive.url(:click, token)}/{{{recipient_token}}}"
    end

    def consolidated?
      consolidated_at.present?
    end
  end
end
