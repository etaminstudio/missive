module Missive
  class ConfigurationError < StandardError; end

  # Settings of the host app, set with Missive.configure. A setting left
  # unset falls back to the Rails credentials, read when needed.
  class Configuration
    attr_writer :postmark_api_token, :webhooks_secret

    # Server API token of the Postmark server used to send messages
    def postmark_api_token
      @postmark_api_token || Rails.application.credentials.postmark_api_token
    end

    # Shared secret expected in the X-Postmark-Secret header of webhooks
    def webhooks_secret
      @webhooks_secret || Rails.application.credentials.dig(:postmark, :webhooks_secret)
    end
  end

  def self.config
    @config ||= Configuration.new
  end

  def self.configure
    yield config
  end

  # Postmark client used to send messages
  def self.stamp_client
    token = config.postmark_api_token
    raise ConfigurationError, "Missive.config.postmark_api_token is missing" if token.blank?

    Stamp::ApiClient.new(token)
  end
end
