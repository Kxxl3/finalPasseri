class FollowNotification < ApplicationNotification
  def kind = :follow
  def message = 'ha empezado a seguirte'
  def url = Rails.application.routes.url_helpers.profile_path(actor)
end
