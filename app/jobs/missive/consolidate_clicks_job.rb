module Missive
  # Consolidates the clicks of the messages that are due: schedule it daily
  class ConsolidateClicksJob < ApplicationJob
    queue_as { Missive.config.queue_name || ActiveJob::Base.default_queue_name }

    def perform
      ConsolidateClicks.due.find_each { |message| ConsolidateClicks.call(message) }
    end
  end
end
