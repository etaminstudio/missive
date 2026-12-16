module Missive
  # The default unsubscribe page, at /missive/u/:token(/:message_id)
  class UnsubscribesController < ApplicationController
    include Unsubscribing
  end
end
