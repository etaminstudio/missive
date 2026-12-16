module Missive
  # Past Missive.config.click_retention after the send, the raw clicks of a
  # message (tied to recipients) are reduced to counters on its links, and
  # deleted. Each clicker's dispatch keeps the time of their first human
  # click (Dispatch#clicked_at, settled here), as it keeps the first open.
  class ConsolidateClicks
    # The sent messages whose clicks are due for consolidation
    def self.due
      Message.where(sent_at: ..Missive.config.click_retention.ago)
        .where(id: Link.where(consolidated_at: nil).select(:message_id))
    end

    def self.call(message)
      new(message).call
    end

    def initialize(message)
      @message = message
    end

    def call
      stats = ClickStats.new(@message)
      return if stats.consolidated?

      now = Time.current
      link_ids = stats.rows.map { |row| row.link.id }
      ApplicationRecord.transaction do
        settle_clicked_at(stats.first_human_click_at, link_ids)
        stats.rows.each do |row|
          row.link.update!(clicks_count: row.clicks, clickers_count: row.clickers,
            automated_clicks_count: row.automated, consolidated_at: now)
        end
        Click.where(link_id: link_ids).delete_all
      end
    end

    private

    # clicked_at follows each click, but the delivery time may have arrived
    # after a scanner's first clicks: settled once more before the raw
    # clicks go. Only the dispatches whose value differs are written.
    def settle_clicked_at(first_human_click_at, link_ids)
      clicked = @message.dispatches.where(id: Click.where(link_id: link_ids).select(:dispatch_id))
      stale_ids = clicked.pluck(:id, :clicked_at)
        .reject { |id, clicked_at| clicked_at == first_human_click_at[id] }.map(&:first)

      @message.dispatches.where(id: stale_ids).find_each do |dispatch|
        dispatch.update!(clicked_at: first_human_click_at[dispatch.id])
      end
    end
  end
end
