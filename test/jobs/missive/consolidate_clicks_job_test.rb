require "test_helper"

module Missive
  class ConsolidateClicksJobTest < ActiveJob::TestCase
    teardown do
      Missive.instance_variable_set(:@config, nil)
    end

    test "run on the app's default queue" do
      assert_equal ActiveJob::Base.default_queue_name, ConsolidateClicksJob.new.queue_name
    end

    test "run on the queue of the settings" do
      Missive.configure { |config| config.queue_name = "within_1h" }

      assert_equal "within_1h", ConsolidateClicksJob.new.queue_name
    end
  end
end
