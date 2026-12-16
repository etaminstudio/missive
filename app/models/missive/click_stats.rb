module Missive
  # Click counts per link of a sent message: from the raw clicks while they
  # are kept, from the links' counters once consolidated. Automated clicks
  # are counted apart (AutomatedClicks).
  class ClickStats
    Row = Data.define(:link, :clicks, :clickers, :automated)
    # The columns the rules need, plucked rather than loaded as records: a
    # scanned message can gather tens of thousands of clicks
    RawClick = Data.define(:id, :link_id, :dispatch_id, :clicked_at, :crawler)

    def initialize(message)
      @message = message
    end

    # One Row per link, in email order
    def rows
      @rows ||= links.map do |link|
        next Row.new(link:, clicks: link.clicks_count, clickers: link.clickers_count, automated: link.automated_clicks_count) if consolidated?

        human, automated = raw_clicks_by_link.fetch(link.id, []).partition { |click| human?(click) }
        Row.new(link:, clicks: human.size, clickers: human.filter_map(&:dispatch_id).uniq.size, automated: automated.size)
      end
    end

    # Distinct recipients with at least one human click, all links together.
    # Once consolidated, the dispatches' clicked_at tell.
    def clickers_count
      return @message.dispatches.where.not(clicked_at: nil).count if consolidated?

      first_human_click_at.size
    end

    # {dispatch_id => time of its first human click}, from the raw clicks
    def first_human_click_at
      @first_human_click_at ||= raw_clicks.each_with_object({}) do |click, first|
        next if click.dispatch_id.nil? || !human?(click)

        first[click.dispatch_id] ||= click.clicked_at # raw_clicks are in time order
      end
    end

    # The IDs of the raw clicks counted
    def click_ids
      raw_clicks.map(&:id)
    end

    # Consolidation is all or nothing per message (ConsolidateClicks)
    def consolidated?
      links.any?(&:consolidated?)
    end

    private

    def links
      @links ||= @message.links.ordered.to_a
    end

    def raw_clicks
      @raw_clicks ||= Click.where(link_id: links.map(&:id)).order(:clicked_at)
        .pluck(*RawClick.members).map { |values| RawClick.new(*values) }
    end

    def raw_clicks_by_link
      @raw_clicks_by_link ||= raw_clicks.group_by(&:link_id)
    end

    def human?(click)
      automated_click_ids.exclude?(click.id)
    end

    # The rules apply per dispatch (recipient); clicks without one form a
    # group of their own, where only the crawler flag applies
    def automated_click_ids
      @automated_click_ids ||= begin
        delivered_at = Dispatch.where(id: raw_clicks.filter_map(&:dispatch_id).uniq).pluck(:id, :delivered_at).to_h
        raw_clicks.group_by(&:dispatch_id).flat_map { |dispatch_id, clicks|
          AutomatedClicks.of(clicks, delivered_at: delivered_at[dispatch_id])
        }.to_set(&:id)
      end
    end
  end
end
