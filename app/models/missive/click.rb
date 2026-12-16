module Missive
  # A raw click on a link, kept until consolidated into the link's counters
  class Click < ApplicationRecord
    belongs_to :link
    # The recipient's dispatch of the message; nil without a valid token
    belongs_to :dispatch, optional: true

    validates :clicked_at, presence: true
  end
end
