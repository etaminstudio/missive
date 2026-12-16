module Missive
  # Tells automated clicks apart. Mail services and security tools open the
  # links of the emails they receive, sometimes with a real browser. A click
  # is automated when it comes from:
  # - a self-declared crawler (Click#crawler, set at click time);
  # - a burst: the same recipient opening click_burst_links different links
  #   within click_burst_window (a person clicks one or two, a scanner all);
  # - the click_delivery_window after the delivery to the recipient's
  #   server, before anyone could have read the email.
  #
  # Works on the clicks of one dispatch.
  module AutomatedClicks
    module_function

    # The automated ones among a dispatch's clicks, or among clicks without
    # a known recipient (dispatch nil), where only the crawler flag applies
    def of(clicks, delivered_at: nil)
      clicks = clicks.sort_by(&:clicked_at)
      automated = clicks.select(&:crawler)
      return automated if clicks.none?(&:dispatch_id)

      automated |= bursts(clicks)
      automated |= clicks.select { |click| click.clicked_at < delivered_at + Missive.config.click_delivery_window } if delivered_at
      automated
    end

    def bursts(clicks)
      clicks.each_with_index.flat_map do |click, index|
        window = clicks[index..].take_while { |other| other.clicked_at - click.clicked_at <= Missive.config.click_burst_window }
        (window.map(&:link_id).uniq.size >= Missive.config.click_burst_links) ? window : []
      end
    end
  end
end
