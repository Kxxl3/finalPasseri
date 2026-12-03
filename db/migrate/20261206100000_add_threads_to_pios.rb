# Respuestas e hilos.
#   parent_id: el pío al que responde (o al que continúa).
#   thread_id: si el autor se responde a sí mismo, el primer pío de su hilo.
class AddThreadsToPios < ActiveRecord::Migration[6.1]
  def change
    add_reference :pios, :parent, foreign_key: { to_table: :pios, on_delete: :nullify }
    add_reference :pios, :thread, foreign_key: { to_table: :pios, on_delete: :nullify }
    add_column :pios, :thread_parts_count, :integer, null: false, default: 0
  end
end
