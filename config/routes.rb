Missive::Engine.routes.draw do
  namespace :postmark do
    post "webhooks", to: "webhooks#receive"
  end

  # The unsubscribe link of each message: GET shows a confirm page, as mail
  # scanners open every link of an email, and POST (its button, or a
  # one-click unsubscribe from the inbox) unsubscribes
  get "u/:token(/:message_id)", to: "unsubscribes#show", as: :unsubscribe
  post "u/:token(/:message_id)", to: "unsubscribes#create"
end
