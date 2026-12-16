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

    # The test's transaction rolls the migrations back, but the models may
    # keep the columns they read in between: forget them, for the next tests.
    # The tests themselves don't use the models between migrations.
    def after_teardown
      super
      [List, Subscriber].each(&:reset_column_information)
    end

    test "normalizes existing emails before indexing them" do
      john = missive_subscribers(:john)
      migration = migration("add_unique_email_index_to_missive_subscribers")
      migration.migrate(:down)
      set_email(john, " John@Example.com")

      migration.migrate(:up)

      assert_equal "john@example.com", john.reload.email
    end

    test "stops when existing emails only differ by case" do
      jenny = missive_subscribers(:jenny)
      migration = migration("add_unique_email_index_to_missive_subscribers")
      migration.migrate(:down)
      set_email(jenny, "John@example.com")

      error = assert_raises(StandardError) { migration.migrate(:up) }
      assert_match "john@example.com", error.message
    end

    test "stops when existing lists share a name" do
      name = missive_lists(:newsletter).name
      pristine = missive_lists(:pristine)
      migration = migration("add_settings_to_missive_lists")
      migration.migrate(:down)
      execute("UPDATE missive_lists SET name = ? WHERE id = ?", name, pristine.id)

      error = assert_raises(StandardError) { migration.migrate(:up) }
      assert_match name, error.message
    end

    private

    # Without the model, which normalizes emails
    def set_email(subscriber, email)
      execute("UPDATE missive_subscribers SET email = ? WHERE id = ?", email, subscriber.id)
    end

    def execute(sql, *binds)
      ActiveRecord::Base.connection.exec_update(ActiveRecord::Base.sanitize_sql_array([sql, *binds]))
    end

    def migration(name)
      file = Dir[File.join(@dir, "db/migrate/*_#{name}.rb")].sole
      load file
      name.camelize.constantize.new.tap { |m| m.verbose = false }
    end
  end
end
