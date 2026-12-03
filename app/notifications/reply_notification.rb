# Alguien ha respondido a uno de tus píos
class ReplyNotification < ApplicationNotification
  param :pio
  self.dedupe = false

  def kind = :reply
  def message = pio&.voice? ? 'te ha respondido con una nota de voz' : 'ha respondido a tu pío'
  def url = Rails.application.routes.url_helpers.pio_path(pio, anchor: "pio_#{pio.id}")
  def quote = pio&.body.presence&.truncate(120)
end
