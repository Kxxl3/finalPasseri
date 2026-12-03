# Columnas indexadas para buscar avisos sin leer el JSON de `params`:
# quién lo provoca (actor) y sobre qué canción (post).
class AddActorAndPostToNotifications < ActiveRecord::Migration[6.1]
  def change
    add_column :notifications, :actor_id, :bigint
    add_column :notifications, :post_id, :bigint
    add_index :notifications, [:recipient_type, :recipient_id, :read_at], name: 'index_notifications_on_recipient_and_read'
    add_index :notifications, [:type, :actor_id, :post_id]
  end
end
