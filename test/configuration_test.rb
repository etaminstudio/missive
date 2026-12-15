require "test_helper"

class ConfigurationTest < ActiveSupport::TestCase
  teardown do
    Missive.instance_variable_set(:@config, nil)
  end

  test "reads the Postmark credentials by default" do
    credentials = Rails.application.credentials

    assert_equal credentials.postmark_api_token, Missive.config.postmark_api_token
    assert_equal credentials.postmark.webhooks_secret, Missive.config.webhooks_secret
  end

  test "configure overrides the defaults" do
    Missive.configure do |config|
      config.postmark_api_token = "server-token"
      config.webhooks_secret = "shared-secret"
    end

    assert_equal "server-token", Missive.config.postmark_api_token
    assert_equal "shared-secret", Missive.config.webhooks_secret
  end

  test "stamp_client uses the configured token" do
    Missive.configure { |config| config.postmark_api_token = "server-token" }

    client = Missive.stamp_client

    assert_kind_of Missive::Stamp::ApiClient, client
    assert_equal "server-token", client.http_client.api_token
  end

  test "stamp_client refuses a missing token" do
    Missive.config.stub(:postmark_api_token, nil) do
      error = assert_raises(Missive::ConfigurationError) { Missive.stamp_client }
      assert_match "postmark_api_token", error.message
    end
  end
end
