class Comment < ApplicationRecord
  belongs_to :post, counter_cache: true
  belongs_to :user

  validates :content, presence: true, length: { maximum: 500 }

  scope :recent, -> { order(created_at: :desc) }

  after_destroy_commit :remove_notification

  private

  # Quita el aviso "ha comentado en…" de este comentario concreto
  def remove_notification
    candidates = Notification.where(type: 'CommentNotification', post_id: post_id, actor_id: user_id)
    stale = candidates.select do |n|
      n.deserialize_error? || n.params[:comment].nil? || n.params[:comment].id == id
    rescue StandardError
      true
    end
    Notification.where(id: stale.map(&:id)).delete_all
  end
end
