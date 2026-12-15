module Missive
  class Subscriber < ApplicationRecord
    # An address Postmark refuses gets suppressed with its own reason.
    # Defined before including Suppressible, which builds the enum from it.
    SUPPRESSION_REASONS = [*Suppressible::REASONS, :invalid_email].freeze

    include Suppressible

    belongs_to :user, class_name: "::User", optional: true
    has_many :dispatches, dependent: :destroy
    has_many :subscriptions, dependent: :destroy
    has_many :lists, through: :subscriptions

    # Compared case-insensitively: normalized on every write and query, and
    # backed by a unique index on lower(email)
    normalizes :email, with: ->(email) { email.strip.downcase }

    validates :email, presence: true, uniqueness: true
    # Only when the email is written, so that existing invalid addresses can
    # still be updated (e.g. suppressed)
    validate :email_format, if: :email_changed?

    # Ties broken by id, for a stable pagination when many subscribers share
    # a creation time (e.g. an import)
    scope :ordered, -> { order(created_at: :desc, id: :desc) }

    private

    def email_format
      errors.add(:email, :invalid) unless email.blank? || EmailFormat.valid?(email)
    end
  end
end
