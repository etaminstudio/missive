# An app's own unsubscribe page, built on Missive::Unsubscribing
class UnsubscribesController < ApplicationController
  include Missive::Unsubscribing

  # An action of the app's own, still protected from forgery
  def resubscribe
    head :ok
  end

  private

  def render_unsubscribe_page(subscription, form_url)
    render plain: "#{subscription.list.name} #{form_url}"
  end

  def after_unsubscribe(subscription)
    redirect_to "/lists", notice: subscription.list.name
  end

  def invalid_unsubscribe_link
    redirect_to "/"
  end

  # Links of emails sent before carry the message in the query string
  def unsubscribe_message_id
    super || params[:message]
  end
end
