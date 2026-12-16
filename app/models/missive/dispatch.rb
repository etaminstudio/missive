module Missive
  class Dispatch < ApplicationRecord
    include Suppressible

    belongs_to :sender
    belongs_to :subscriber
    belongs_to :message, counter_cache: :dispatches_count
    has_one :list, through: :message
    has_one :subscription, ->(dispatch) { where(list: dispatch.list) }, through: :subscriber, source: :subscriptions

    time_for_a_boolean :sent
    time_for_a_boolean :delivered
    time_for_a_boolean :opened
    time_for_a_boolean :clicked

    # The recipient's clicks on the message's links; the database foreign
    # key nullifies them when the dispatch goes
    has_many :clicks, inverse_of: :dispatch, dependent: nil

    validates :message, uniqueness: {scope: :subscriber,
                                     message: "should be dispatched once per subscriber"}

    # clicked_at is the time of the first human click, as opened_at is the
    # first open. Evaluated again at each click: a scanner's first click sets
    # it, the burst its next clicks reveal clears it again.
    def refresh_clicked_at!
      recorded = clicks.to_a
      first_human_click_at = (recorded - AutomatedClicks.of(recorded, delivered_at:)).map(&:clicked_at).min
      update!(clicked_at: first_human_click_at) unless clicked_at == first_human_click_at
    end
  end
end
