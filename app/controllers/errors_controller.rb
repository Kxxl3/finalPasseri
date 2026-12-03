class ErrorsController < ApplicationController
  skip_before_action :remember_public_page

  def not_found
    render 'errors/not_found', status: :not_found, layout: 'application'
  end
end
