# Alguien ha citado un fragmento de tu canción en un pío
class QuoteNotification < ApplicationNotification
  param :post, :pio
  self.dedupe = false

  def kind = :quote
  def message = "ha citado un momento de «#{post.title}»"
  def url = Rails.application.routes.url_helpers.pio_path(pio)
  def quote = pio&.body.presence&.truncate(120)
end
