Missive::Engine.routes.draw do
  namespace :postmark do
    post "webhooks", to: "webhooks#receive"
  end

  # The unsubscribe link of each message: GET shows a confirm page, as mail
  # scanners open every link of an email, and POST (its button, or a
  # one-click unsubscribe from the inbox) unsubscribes
  get "u/:token(/:message_id)", to: "unsubscribes#show", as: :unsubscribe
  post "u/:token(/:message_id)", to: "unsubscribes#create"

  # The redirect of tracked links. The recipient token rides the path rather
  # than the query string, which privacy features and link rewriters may
  # strip. Optional: a link opened without it still redirects.
  get "c/:token(/:recipient_token)", to: "clicks#show", as: :click
end
