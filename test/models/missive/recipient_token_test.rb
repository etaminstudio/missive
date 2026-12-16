require "test_helper"

module Missive
  class RecipientTokenTest < ActiveSupport::TestCase
    test "resolve a token to its subscriber ID" do
      assert_equal 42, RecipientToken.resolve(RecipientToken.generate(42))
    end

    test "is a short, plain URL path segment: ID and digest joined by a dash" do
      assert_match(/\A42-[0-9a-f]{12}\z/, RecipientToken.generate(42))
      assert_operator RecipientToken.generate(123_456).length, :<=, 20
    end

    test "reject a token whose ID was changed" do
      digest = RecipientToken.generate(42).split("-").last

      assert_nil RecipientToken.resolve("43-#{digest}")
    end

    test "reject missing and malformed tokens" do
      [nil, "", "42", "{{{recipient_token}}}"].each { |token| assert_nil RecipientToken.resolve(token) }
    end
  end
end
