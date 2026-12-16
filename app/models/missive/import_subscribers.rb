require "csv"

module Missive
  # Subscribes the addresses of a CSV file, or of pasted text (one address
  # per line), to a list.
  #
  # The CSV's first column is `email`, its separator a comma or a semicolon.
  # Other columns named after a column of missive_subscribers (first_name…)
  # are stored on the new subscribers, a blank cell getting the column's
  # default; the others are ignored.
  #
  # Idempotent: importing a file again creates no duplicates. Atomic: when a
  # row can't be saved, nothing is. Invalid addresses are left out, and
  # listed in the result. Bulk queries keep large files fast.
  class ImportSubscribers
    # Subscriber columns a file can't set
    PROTECTED_COLUMNS = %w[id email user_id suppressed_at suppression_reason created_at updated_at].freeze

    # read: data rows or lines; created: subscriptions added to the list;
    # existing: addresses already subscribed (or repeated); skipped: rows
    # without an email; rejected: invalid addresses; suppressed: subscribers
    # in the file whose address is suppressed, who receive nothing;
    # subscriber_ids: the reachable subscribers newly subscribed; error: why
    # nothing was imported
    Result = Data.define(:read, :created, :existing, :skipped, :rejected, :suppressed, :subscriber_ids, :error) do
      def ok? = error.nil?
    end

    def self.call(list, csv: nil, addresses: nil)
      new(list).call(csv:, addresses:)
    end

    def initialize(list)
      @list = list
    end

    def call(csv: nil, addresses: nil)
      addresses.present? ? import_addresses(addresses) : import_csv(csv.to_s)
    rescue CSV::MalformedCSVError => error
      failure(:malformed_csv, detail: error.message)
    rescue ActiveRecord::ActiveRecordError => error
      # The database's message may hold SQL and other rows' values: logged,
      # not shown
      Rails.logger.error("Missive: subscriber import into list #{@list.id} failed: #{error.class}: #{error.message}")
      failure(:not_saved)
    end

    private

    def import_csv(csv)
      csv = csv.dup.force_encoding("UTF-8").delete_prefix("\u{FEFF}")
      first_line = csv.lines.first.to_s
      separator = (first_line.count(";") > first_line.count(",")) ? ";" : ","
      table = CSV.parse(csv, headers: true, col_sep: separator, header_converters: ->(header) { header.to_s.strip })
      return failure(:invalid_headers) unless table.headers.first.casecmp?("email")

      columns = table.headers.drop(1) & (Subscriber.column_names - PROTECTED_COLUMNS)
      defaults = Subscriber.column_defaults
      rows = table.map do |row|
        values = columns.to_h { |column| [column.to_sym, row[column]&.strip.presence || defaults[column]] }
        {email: row[0].to_s.strip.downcase, **values}
      end
      import(rows)
    end

    def import_addresses(addresses)
      lines = addresses.lines.map(&:strip).compact_blank
      import(lines.map { |line| {email: line.downcase} }, rejected_as: lines)
    end

    # insert_all skips the validations and callbacks: the email is checked
    # here, and the list's counter is reset. Every row has the same keys.
    def import(rows, rejected_as: nil)
      with_email = rows.select { |row| row[:email].present? }
      valid, invalid = with_email.partition { |row| EmailFormat.valid?(row[:email]) }
      rejected = invalid.map { |row| rejected_as ? rejected_as[rows.index(row)] : row[:email] }
      # Repeated addresses: the first one wins
      unique = valid.uniq { |row| row[:email] }
      emails = unique.map { |row| row[:email] }
      new_ids = []
      suppressed_ids = []

      Subscription.transaction do
        known = Subscriber.where(email: emails).pluck(:email).to_set
        new_rows = unique.reject { |row| known.include?(row[:email]) }
        Subscriber.insert_all(new_rows, record_timestamps: true) if new_rows.any?

        subscribers = Subscriber.where(email: emails)
        suppressed_ids = subscribers.suppressed.pluck(:id)
        ids = subscribers.pluck(:id)
        new_ids = ids - Subscription.where(list: @list, subscriber_id: ids).pluck(:subscriber_id)
        Subscription.insert_all(new_ids.map { |id| {list_id: @list.id, subscriber_id: id} }, record_timestamps: true) if new_ids.any?
        List.reset_counters(@list.id, :subscriptions)
      end

      Result.new(read: rows.size, created: new_ids.size, existing: valid.size - new_ids.size,
        skipped: rows.size - with_email.size, rejected:, suppressed: suppressed_ids.size,
        subscriber_ids: new_ids - suppressed_ids, error: nil)
    end

    def failure(key, detail: nil)
      error = I18n.t("missive.import_subscribers.errors.#{key}", detail:)
      Result.new(read: 0, created: 0, existing: 0, skipped: 0, rejected: [], suppressed: 0, subscriber_ids: [], error:)
    end
  end
end
