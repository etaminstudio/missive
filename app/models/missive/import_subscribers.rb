require "csv"

module Missive
  # Subscribes the addresses of a CSV file, or of pasted text (one address
  # per line), to a list.
  #
  # The CSV's first column is `email`, its separator a comma or a semicolon.
  # Other columns named after a column of missive_subscribers (first_name…)
  # are stored on the new subscribers; the others are ignored.
  #
  # Idempotent: importing a file again creates no duplicates. Atomic: when a
  # row can't be saved, nothing is. Invalid addresses are left out, and
  # listed in the result. Bulk queries keep large files fast.
  class ImportSubscribers
    # Subscriber columns a file can't set
    PROTECTED_COLUMNS = %w[id email user_id suppressed_at suppression_reason created_at updated_at].freeze

    # read: data rows or lines; created: subscriptions added to the list;
    # existing: addresses already subscribed (or repeated); skipped: rows
    # without an email; rejected: invalid addresses; subscriber_ids: the
    # subscribers newly subscribed; error: why nothing was imported
    Result = Data.define(:read, :created, :existing, :skipped, :rejected, :subscriber_ids, :error) do
      def ok? = error.nil?
    end

    def self.call(list, csv: nil, addresses: nil)
      new(list).call(csv:, addresses:)
    end

    def initialize(list)
      @list = list
    end

    def call(csv: nil, addresses: nil)
      addresses ? import_addresses(addresses) : import_csv(csv.to_s)
    rescue CSV::MalformedCSVError => error
      failure(:malformed_csv, detail: error.message)
    rescue ActiveRecord::ActiveRecordError => error
      failure(:not_saved, detail: error.message)
    end

    private

    def import_csv(csv)
      csv = csv.dup.force_encoding("UTF-8").delete_prefix("\u{FEFF}")
      separator = (csv.lines.first.to_s.count(";") > csv.lines.first.to_s.count(",")) ? ";" : ","
      table = CSV.parse(csv, headers: true, col_sep: separator)
      return failure(:invalid_headers) unless table.headers.first.to_s.strip.casecmp?("email")

      columns = table.headers.drop(1).compact.map(&:strip) & (Subscriber.column_names - PROTECTED_COLUMNS)
      rows = table.map do |row|
        values = columns.to_h { |column| [column.to_sym, row[column]&.strip.presence] }
        {email: row[0].to_s.strip.downcase, **values}
      end
      import(rows)
    end

    def import_addresses(addresses)
      lines = addresses.lines.map(&:strip).compact_blank
      import(lines.map { |line| {email: line.downcase} }, rejected_as: lines)
    end

    # insert_all skips the validations and callbacks: the email is checked
    # here, and the list's counter is reset
    def import(rows, rejected_as: nil)
      with_email = rows.select { |row| row[:email].present? }
      valid, invalid = with_email.partition { |row| EmailFormat.valid?(row[:email]) }
      rejected = invalid.map { |row| rejected_as ? rejected_as[rows.index(row)] : row[:email] }
      # Repeated addresses: the first one wins
      unique = valid.uniq { |row| row[:email] }
      emails = unique.map { |row| row[:email] }
      subscriber_ids = []

      Subscription.transaction do
        known = Subscriber.where(email: emails).pluck(:email).to_set
        new_rows = unique.reject { |row| known.include?(row[:email]) }
        Subscriber.insert_all(new_rows.map { |row| row_with_all_columns(row, new_rows) }, record_timestamps: true) if new_rows.any?

        ids = Subscriber.where(email: emails).pluck(:id)
        subscriber_ids = ids - Subscription.where(list: @list, subscriber_id: ids).pluck(:subscriber_id)
        Subscription.insert_all(subscriber_ids.map { |id| {list_id: @list.id, subscriber_id: id} }, record_timestamps: true) if subscriber_ids.any?
        List.reset_counters(@list.id, :subscriptions)
      end

      Result.new(read: rows.size, created: subscriber_ids.size, existing: valid.size - subscriber_ids.size,
        skipped: rows.size - with_email.size, rejected:, subscriber_ids:, error: nil)
    end

    # insert_all needs the same keys in every row
    def row_with_all_columns(row, rows)
      keys = rows.flat_map(&:keys).uniq
      keys.to_h { |key| [key, row[key]] }
    end

    def failure(key, detail: nil)
      error = I18n.t("missive.import_subscribers.errors.#{key}", detail:)
      Result.new(read: 0, created: 0, existing: 0, skipped: 0, rejected: [], subscriber_ids: [], error:)
    end
  end
end
