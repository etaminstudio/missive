require "test_helper"

module Missive
  class EmailFormatTest < ActiveSupport::TestCase
    test "accepts ordinary addresses" do
      assert EmailFormat.valid?("casey@example.com")
      assert EmailFormat.valid?("first.last+tag@sub.domain-x.fr")
      assert EmailFormat.valid?("o'brien@example.co.uk")
    end

    test "refuses a domain without a dot, as Postmark does" do
      assert_not EmailFormat.valid?("casey@ai")
    end

    test "refuses consecutive, leading or trailing dots in the local part" do
      assert_not EmailFormat.valid?("a.n.dy...ho.w@example.com")
      assert_not EmailFormat.valid?(".casey@example.com")
      assert_not EmailFormat.valid?("casey.@example.com")
    end

    test "refuses missing or empty parts" do
      [nil, "", "casey", "@example.com", "casey@"].each do |email|
        assert_not EmailFormat.valid?(email), email.inspect
      end
    end

    test "refuses characters outside Postmark's sets" do
      ["casé@example.com", "ca sey@example.com", "casey@exa_mple.com", "casey@exam ple.com"].each do |email|
        assert_not EmailFormat.valid?(email), email
      end
    end

    test "refuses addresses over the RFC 5321 lengths" do
      assert_not EmailFormat.valid?("#{"a" * 65}@example.com")
      assert_not EmailFormat.valid?("#{"a" * 64}@#{"b" * 200}.com")
    end
  end
end
