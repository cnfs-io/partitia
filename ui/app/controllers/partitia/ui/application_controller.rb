module Partitia
  module Ui
    class ApplicationController < ActionController::Base
      # Explicit, as ActionController::Base is not the host's: the console's forms carry the token
      protect_from_forgery with: :exception
    end
  end
end
