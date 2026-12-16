module Missive
  # Past Missive.config.click_retention after the send, the raw clicks of a
  # message (tied to recipients) are reduced to counters on its links, and
  # deleted. Each clicker's dispatch keeps the time of their first human
  # click (Dispatch#clicked_at, settled here), as it keeps the first open.
  class ConsolidateClicks
    # The sent messages whose clicks are due: links not consolidated yet, or
    # raw clicks left on consolidated links (recorded during a consolidation)
    def self.due
      links = Link.where(consolidated_at: nil).or(Link.where(id: Click.select(:link_id)))
      Message.where(sent_at: ..Missive.config.click_retention.ago).where(id: links.select(:message_id))
    end

    def self.call(message)
      new(message).call
    end

    def initialize(message)
      @message = message
    end

    def call
      ApplicationRecord.transaction do
        # Clicks recorded meanwhile wait for the next run: only the clicks
        # read here are deleted
        @message.links.lock.load
        stats = ClickStats.new(@message)
        stats.consolidated? ? add_left_clicks(stats) : consolidate(stats)
      end
    end

    private

    def consolidate(stats)
      now = Time.current
      settle_clicked_at(stats.first_human_click_at, stats.click_ids)
      stats.rows.each do |row|
        row.link.update!(clicks_count: row.clicks, clickers_count: row.clickers,
          automated_clicks_count: row.automated, consolidated_at: now)
      end
      Click.where(id: stats.click_ids).delete_all
    end

    # Clicks recorded on a link while it was being consolidated: added to its
    # counters (as clicks only, their recipients counted already or never),
    # then deleted
    def add_left_clicks(stats)
      clicks = Click.where(link_id: stats.rows.map { |row| row.link.id }).pluck(:id, :link_id, :crawler)
      clicks.group_by { |_id, link_id, _crawler| link_id }.each do |link_id, link_clicks|
        automated = link_clicks.count { |_id, _link_id, crawler| crawler }
        Link.update_counters(link_id, clicks_count: link_clicks.size - automated, automated_clicks_count: automated)
      end
      Click.where(id: clicks.map(&:first)).delete_all
    end

    # clicked_at follows each click, but the delivery time may have arrived
    # after a scanner's first clicks: settled once more before the raw
    # clicks go. Only the dispatches whose value differs are written.
    def settle_clicked_at(first_human_click_at, click_ids)
      clicked = @message.dispatches.where(id: Click.where(id: click_ids).select(:dispatch_id))
      stale_ids = clicked.pluck(:id, :clicked_at)
        .reject { |id, clicked_at| clicked_at == first_human_click_at[id] }.map(&:first)

      @message.dispatches.where(id: stale_ids).find_each do |dispatch|
        dispatch.update!(clicked_at: first_human_click_at[dispatch.id])
      end
    end
  end
end
