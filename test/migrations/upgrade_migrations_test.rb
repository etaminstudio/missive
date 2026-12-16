require "test_helper"
require "generators/missive/install_generator"

module Missive
  # Runs the upgrade migrations on data an app may already have
  class UpgradeMigrationsTest < ActiveSupport::TestCase
    setup do
      @dir = Dir.mktmpdir
      Generators::InstallGenerator.start([], destination_root: @dir, quiet: true)
    end

    teardown do
      FileUtils.remove_entry(@dir)
    end

    test "normalizes existing emails before indexing them" do
      migration = migration("add_unique_email_index_to_missive_subscribers")
      migration.migrate(:down)
      set_email(missive_subscribers(:john), " John@Example.com")

      migration.migrate(:up)

      assert_equal "john@example.com", missive_subscribers(:john).reload.email
    end

    test "stops when existing emails only differ by case" do
      migration = migration("add_unique_email_index_to_missive_subscribers")
      migration.migrate(:down)
      set_email(missive_subscribers(:jenny), "John@example.com")

      error = assert_raises(StandardError) { migration.migrate(:up) }
      assert_match "john@example.com", error.message
    end

    test "stops when existing lists share a name" do
      migration = migration("add_settings_to_missive_lists")
      migration.migrate(:down)
      missive_lists(:pristine).update_column(:name, missive_lists(:newsletter).name)

      error = assert_raises(StandardError) { migration.migrate(:up) }
      assert_match missive_lists(:newsletter).name, error.message
    end

    private

    # Without the model, which normalizes emails
    def set_email(subscriber, email)
      Subscriber.where(id: subscriber).update_all(["email = ?", email])
    end

    def migration(name)
      file = Dir[File.join(@dir, "db/migrate/*_#{name}.rb")].sole
      load file
      name.camelize.constantize.new.tap { |m| m.verbose = false }
    end
  end
end
