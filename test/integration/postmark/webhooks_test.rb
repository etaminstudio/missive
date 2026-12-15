require "test_helper"

module Missive
  class Postmark::WebhooksTest < ActionDispatch::IntegrationTest
    include Engine.routes.url_helpers

    setup do
      @routes = Engine.routes
      @headers = {"HTTP_X_POSTMARK_SECRET" => Rails.application.credentials.postmark.webhooks_secret}
      @subscriber = missive_subscribers(:john)
    end

    test "receive wrong payload" do
      @payload = {"foo" => "bar", "Recipient" => @subscriber.email}

      action
      assert_equal 422, status
      assert_match "Webhook payload not supported", response.body
    end

    test "receive wrong secret" do
      @payload = {"key" => "value"}
      @headers = {"HTTP_X_POSTMARK_SECRET" => "WRONG"}

      action
      assert_equal 401, status
      assert_match "Cannot verify webhook", response.body
    end

    test "refuse every request when no secret is configured" do
      @payload = {"key" => "value"}
      @headers = {}

      Missive.config.stub(:webhooks_secret, nil) { action }
      assert_equal 401, status
      assert_match "Cannot verify webhook", response.body
    end

    private

    def action
      post postmark_webhooks_path, headers: @headers, env: {RAW_POST_DATA: @payload.to_json}
    end
  end
end
