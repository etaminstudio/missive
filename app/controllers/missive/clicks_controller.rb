module Missive
  # The redirect behind every tracked link: records the click, then sends
  # the reader on to the link's URL. Only URLs registered at send time are
  # reachable, so it can't serve as an open redirect.
  class ClicksController < ApplicationController
    def show
      link = Link.find_by(token: params[:token])
      return redirect_to(main_app.respond_to?(:root_path) ? main_app.root_path : "/") if link.nil?

      # Mail scanners often probe links with HEAD (routed like GET): not a click
      record_click(link) unless request.head?
      redirect_to link.url, allow_other_host: true
    end

    private

    def record_click(link)
      crawler = CrawlerDetect.is_crawler?(request.user_agent.to_s)

      # Once consolidated, the raw clicks are gone: only the counter moves,
      # and nothing about the reader is stored any more
      if link.consolidated?
        Link.update_counters(link.id, clicks_count: 1) unless crawler
        return
      end

      click = link.clicks.create!(
        dispatch_id: recipient_dispatch_id(link),
        clicked_at: Time.current,
        user_agent: request.user_agent.to_s.first(255).presence,
        ip_network:,
        crawler:
      )
      click.dispatch&.refresh_clicked_at!
    end

    # The dispatch of the link's message to the subscriber behind the
    # recipient token: only an actual recipient of that message counts.
    # Read from the path only (params would also take a query param).
    def recipient_dispatch_id(link)
      subscriber_id = RecipientToken.resolve(request.path_parameters[:recipient_token])
      Dispatch.where(message_id: link.message_id, subscriber_id:).pick(:id) if subscriber_id
    end

    # The client's /24 (IPv4) or /48 (IPv6) network, never the full address
    def ip_network
      ip = IPAddr.new(request.remote_ip)
      prefix = ip.ipv4? ? 24 : 48
      "#{ip.mask(prefix)}/#{prefix}"
    rescue IPAddr::InvalidAddressError
      nil
    end
  end
end
