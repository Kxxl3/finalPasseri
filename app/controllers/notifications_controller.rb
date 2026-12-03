class NotificationsController < ApplicationController
  before_action :authenticate_user!

  def index
    records = current_user.notifications.newest_first
                          .includes(actor: { user_photo_attachment: :blob }, post: { photo_attachment: :blob })
                          .limit(100)
    # Se descartan los avisos cuyo contenido ya no existe (p. ej. un comentario borrado)
    @notifications = records.reject(&:deserialize_error?)
    @unread_ids = records.select(&:unread?).map(&:id).to_set
    @groups = @notifications.group_by { |n| day_label(n.created_at) }

    # Al abrir la página se dan por leídos
    current_user.notifications.unread.mark_as_read! if @unread_ids.any?
  end

  private

  def day_label(time)
    date = time.to_date
    return 'Hoy' if date == Date.current
    return 'Ayer' if date == Date.yesterday
    return 'Esta semana' if date > 7.days.ago.to_date

    'Anteriores'
  end
end
