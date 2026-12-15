require "test_helper"
require "generators/missive/install_generator"

module Missive
  class InstallGeneratorTest < Rails::Generators::TestCase
    tests Missive::Generators::InstallGenerator
    destination File.expand_path("../../../../tmp", __FILE__)
    setup :prepare_destination

    test "creates migration file" do
      run_generator
      assert_migration "db/migrate/install_missive.rb", /class InstallMissive/
    end

    test "injects the correct Rails version in migration file" do
      run_generator
      assert_migration "db/migrate/install_missive.rb", /< ActiveRecord::Migration\[#{ActiveRecord::Migration.current_version}\]/
    end

    test "creates the migrations added since the first version" do
      run_generator
      assert_migration "db/migrate/add_settings_to_missive_lists.rb", /class AddSettingsToMissiveLists/
      assert_migration "db/migrate/add_names_to_missive_subscribers.rb", /class AddNamesToMissiveSubscribers/
      assert_migration "db/migrate/add_unique_email_index_to_missive_subscribers.rb", /class AddUniqueEmailIndexToMissiveSubscribers/
    end

    test "only adds the missing migrations when run again with --skip" do
      dir = File.join(destination_root, "db/migrate")
      FileUtils.mkdir_p(dir)
      File.write(File.join(dir, "20250101000000_install_missive.rb"), "class InstallMissive < ActiveRecord::Migration[7.2]; end\n")

      run_generator ["--skip"]

      assert_equal 1, Dir[File.join(dir, "*_install_missive.rb")].size
      assert_migration "db/migrate/add_settings_to_missive_lists.rb"
    end
  end
end
