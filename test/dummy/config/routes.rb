Rails.application.routes.draw do
  mount Missive::Engine => "/missive"

  # An app's own unsubscribe route (test/integration/unsubscribes_test.rb)
  get "unsubscribe/:token(/:message_id)", to: "unsubscribes#show", as: :app_unsubscribe
  post "unsubscribe/:token(/:message_id)", to: "unsubscribes#create"
  post "resubscribe", to: "unsubscribes#resubscribe"
end
