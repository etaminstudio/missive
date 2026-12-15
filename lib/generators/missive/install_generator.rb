# frozen_string_literal: true

require "rails/generators"
require "rails/generators/migration"
require "rails/generators/active_record"

module Missive
  module Generators
    class InstallGenerator < Rails::Generators::Base
      include Rails::Generators::Migration

      source_root File.expand_path("templates", __dir__)

      def self.next_migration_number(dirname)
        ::ActiveRecord::Generators::Base.next_migration_number(dirname)
      end

      # In order: run the generator again after upgrading the gem, with
      # --skip, to get only the migrations an app doesn't have yet
      MIGRATIONS = %w[
        install_missive
        add_settings_to_missive_lists
        add_names_to_missive_subscribers
        add_unique_email_index_to_missive_subscribers
      ].freeze

      def copy_missive_migrations
        MIGRATIONS.each do |name|
          migration_template "migrations/#{name}.rb.erb", "db/migrate/#{name}.rb"
        end
      end

      private

      def migration_class_name
        if Rails::VERSION::MAJOR >= 5
          "ActiveRecord::Migration[#{ActiveRecord::Migration.current_version}]"
        else
          "ActiveRecord::Migration"
        end
      end
    end
  end
end
