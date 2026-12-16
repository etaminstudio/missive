module Missive
  class ConfigurationError < StandardError; end

  # Settings of the host app, set with Missive.configure. The Postmark
  # settings left unset fall back to the Rails credentials, read when needed.
  class Configuration
    attr_writer :postmark_api_token, :webhooks_secret

    # Suppressions of a subscription that an unsubscribe leaves as they are
    attr_accessor :unsubscribe_kept_suppressions

    # Builds the full URL of the unsubscribe links, for an app that serves
    # them from its own controller: called with the token and the message ID
    # (or nil). Unset, the links go to /missive/u/:token/:message_id.
    attr_accessor :unsubscribe_url

    # Adds variables to each recipient's template model when sending, for
    # the {{{placeholders}}} of the mail: called with the subscription and
    # the message, returns a Hash
    attr_accessor :recipient_variables

    def initialize
      @unsubscribe_kept_suppressions = %w[hard_bounce spam_complaint manual_suppression]
    end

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

  # Full URL of an engine route, for emails: needs the engine mounted under
  # its default name (mount Missive::Engine => "/missive"), and a host in the
  # app's routes or mailer default URL options
  def self.url(route, *args)
    host_routes = Rails.application.routes
    unless host_routes.url_helpers.respond_to?(:missive_path)
      raise ConfigurationError, "Mount Missive::Engine in the app's routes, under its default name"
    end

    options = ActionMailer::Base.default_url_options.merge(host_routes.default_url_options)
    Engine.routes.url_helpers.public_send(:"#{route}_url", *args, script_name: host_routes.url_helpers.missive_path, **options)
  end
end
