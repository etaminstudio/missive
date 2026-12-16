module Missive
  # Identifies the recipient in click redirects: the subscriber ID and a
  # short HMAC, so that a click can't be forged for someone else. Short on
  # purpose: it is repeated in every link of every email.
  module RecipientToken
    DIGEST_LENGTH = 12
    # A plain URL path character, in neither an ID nor a hex digest. Not a
    # dot: Rails and web servers read it as a file extension.
    SEPARATOR = "-"

    module_function

    def generate(subscriber_id)
      "#{subscriber_id}#{SEPARATOR}#{digest(subscriber_id)}"
    end

    # The subscriber ID, or nil for a missing or tampered token
    def resolve(token)
      id, given_digest = token.to_s.split(SEPARATOR, 2)
      return if id.blank? || given_digest.blank?

      id.to_i if ActiveSupport::SecurityUtils.secure_compare(given_digest, digest(id))
    end

    def digest(subscriber_id)
      key = Rails.application.key_generator.generate_key("newsletter recipient token", 32)
      OpenSSL::HMAC.hexdigest("SHA256", key, subscriber_id.to_s).first(DIGEST_LENGTH)
    end
  end
end
