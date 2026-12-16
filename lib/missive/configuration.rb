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

    # Click tracking: clicks are automated when click_burst_links different
    # links are opened within click_burst_window by the same recipient, or
    # within click_delivery_window after the delivery. Raw clicks are kept
    # click_retention after the send, then consolidated.
    attr_accessor :click_burst_window, :click_burst_links, :click_delivery_window, :click_retention

    # Queue of Missive's jobs; unset, the app's default queue
    attr_accessor :queue_name

    def initialize
      @unsubscribe_kept_suppressions = %w[hard_bounce spam_complaint manual_suppression]
      @click_burst_window = 10.seconds
      @click_burst_links = 3
      @click_delivery_window = 30.seconds
      @click_retention = 30.days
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

  # Full URL of an unsubscribe link: the unsubscribe_url setting when set,
  # or else the engine's route
  def self.unsubscribe_url(token, message_id)
    return config.unsubscribe_url.call(token, message_id) if config.unsubscribe_url

    url(:unsubscribe, token, message_id)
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
