module Missive
  module Suppressible
    extend ActiveSupport::Concern

    REASONS = %i[hard_bounce spam_complaint manual_suppression].freeze

    included do
      time_for_a_boolean :suppressed

      # A model can add reasons by defining SUPPRESSION_REASONS before
      # including this concern: an enum can't be redefined afterwards
      enum :suppression_reason, const_defined?(:SUPPRESSION_REASONS, false) ? self::SUPPRESSION_REASONS : REASONS

      scope :suppressed, -> { where.not(suppressed_at: nil) }
      scope :not_suppressed, -> { where(suppressed_at: nil) }

      validates :suppression_reason, presence: true, if: :suppressed?

      def suppress!(reason:)
        self.suppression_reason = reason
        suppressed!
        save!
      end

      def unsuppress!
        update!(suppressed_at: nil, suppression_reason: nil)
      end
    end
  end
end
