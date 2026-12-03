class AddPlaysCountToPosts < ActiveRecord::Migration[6.1]
  def change
    add_column :posts, :plays_count, :integer, null: false, default: 0
    add_column :posts, :comments_count, :integer, null: false, default: 0
    add_index :posts, :created_at

    reversible do |dir|
      dir.up do
        execute <<~SQL
          UPDATE posts SET comments_count = (SELECT COUNT(*) FROM comments WHERE comments.post_id = posts.id)
        SQL
      end
    end
  end
end
