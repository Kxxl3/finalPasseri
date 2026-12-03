# Alguien ha respondido a uno de tus píos
class ReplyNotification < ApplicationNotification
  param :pio
  self.dedupe = false

  def kind = :reply
  def message = 'ha respondido a tu pío'
  def url = Rails.application.routes.url_helpers.pio_path(pio, anchor: "pio_#{pio.id}")
  def quote = pio&.body&.truncate(120)
end
