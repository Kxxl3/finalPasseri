# A alguien le ha gustado tu pío
class PioLikeNotification < ApplicationNotification
  param :pio

  def kind = :like
  def message = 'le ha gustado tu pío'
  def url = Rails.application.routes.url_helpers.pio_path(pio)
  def quote = pio&.body.presence&.truncate(120)
end
