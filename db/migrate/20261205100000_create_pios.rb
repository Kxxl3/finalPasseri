# Un "pío": publicación corta (280 caracteres) que puede citar un fragmento de una canción.
class CreatePios < ActiveRecord::Migration[6.1]
  def change
    create_table :pios do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.text :body, null: false
      t.references :post, foreign_key: { on_delete: :nullify }
      t.decimal :clip_start, precision: 8, scale: 2
      t.decimal :clip_end, precision: 8, scale: 2
      # Duración de la canción al citarla, para situar el fragmento sobre la forma de onda
      t.decimal :track_duration, precision: 8, scale: 2
      t.timestamps
    end
    add_index :pios, :created_at
    add_column :posts, :pios_count, :integer, null: false, default: 0
    add_column :notifications, :pio_id, :bigint
    add_index :notifications, [:type, :actor_id, :pio_id]
  end
end
