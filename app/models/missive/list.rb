module Missive
  class List < ApplicationRecord
    belongs_to :sender
    has_many :messages, dependent: :destroy
    has_many :subscriptions, dependent: :destroy
    has_many :subscribers, through: :subscriptions

    # Prefixed, as public and private are Ruby keywords: visibility_public?,
    # List.visibility_private… Private by default, so that a new list stays
    # hidden until it is made public.
    enum :visibility, {public: 0, private: 1}, prefix: true, default: :private

    # At most one default list (e.g. for a subscription form) and one preview
    # list (to send a message to before its real send): marking one unmarks
    # the other
    before_save :unmark_other_default_lists, if: -> { default_list? && default_list_changed? }
    before_save :unmark_other_preview_lists, if: -> { preview_list? && preview_list_changed? }

    validates :name, presence: true, uniqueness: true

    # The default list first, then public lists, then private lists, by name
    scope :ordered, -> { order(default_list: :desc, visibility: :asc, name: :asc) }

    def self.default
      find_by(default_list: true)
    end

    def self.preview
      find_by(preview_list: true)
    end

    def to_s
      name || super
    end

    # The name followed by the description, in parentheses
    def full_name
      description.present? ? "#{name} (#{description})" : name
    end

    private

    # update_all, so that the other list's validations and callbacks don't
    # run (an app may forbid unmarking its default list directly)
    def unmark_other_default_lists
      self.class.where.not(id:).where(default_list: true).update_all(default_list: false)
    end

    def unmark_other_preview_lists
      self.class.where.not(id:).where(preview_list: true).update_all(preview_list: false)
    end
  end
end
