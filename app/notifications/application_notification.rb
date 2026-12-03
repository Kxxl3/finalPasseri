# Base de los avisos de Passeri. Se guardan en la tabla `notifications` (librería noticed).
#
#   LikeNotification.notify(recipient: post.user, actor: current_user, post: post)
#   LikeNotification.retract(recipient: post.user, actor: current_user, post: post)
#   PioLikeNotification.notify(recipient: pio.user, actor: current_user, pio: pio)
class ApplicationNotification < Noticed::Base
  deliver_by :database, format: :to_database

  param :actor

  # Si es true, no se repite el aviso mientras exista uno igual (mismo actor, canción y pío).
  class_attribute :dedupe, default: true

  def self.notify(recipient:, actor:, post: nil, pio: nil, **extra)
    return if recipient.nil? || recipient == actor
    return if dedupe && scope_for(recipient, actor, post, pio).exists?

    with(actor: actor, post: post, pio: pio, **extra).deliver(recipient)
  end

  # Borra el aviso cuando la acción se deshace (quitar "me gusta", dejar de seguir…)
  def self.retract(recipient:, actor:, post: nil, pio: nil)
    scope_for(recipient, actor, post, pio).delete_all if recipient
  end

  def self.scope_for(recipient, actor, post, pio = nil)
    Notification.where(recipient: recipient, type: name, actor_id: actor.id, post_id: post&.id, pio_id: pio&.id)
  end

  def to_database
    { type: self.class.name, params: params.compact,
      actor_id: params[:actor]&.id, post_id: params[:post]&.id, pio_id: params[:pio]&.id }
  end

  def actor = params[:actor]
  def post = params[:post]
  def pio = params[:pio]

  # Para la vista: tipo (icono/color), texto y enlace
  def kind = raise(NotImplementedError)
  def message = raise(NotImplementedError)
  def url = Rails.application.routes.url_helpers.post_path(post)
  def quote = nil
end
