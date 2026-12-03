class ErrorsController < ApplicationController
  def not_found
    render 'errors/not_found', status: :not_found, layout: user_signed_in? ? 'application' : 'devise'
  end
end
