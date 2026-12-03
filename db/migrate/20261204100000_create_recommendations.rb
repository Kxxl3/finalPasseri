class CreateRecommendations < ActiveRecord::Migration[6.1]
  def change
    create_table :recommendations do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.references :post, null: false, foreign_key: { on_delete: :cascade }
      t.timestamps
    end
    add_index :recommendations, [:user_id, :post_id], unique: true
    add_index :recommendations, [:user_id, :created_at]
    add_column :posts, :recommendations_count, :integer, null: false, default: 0
  end
end
