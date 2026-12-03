# Un usuario recomienda una canción a sus seguidores (como un "repost").
class Recommendation < ApplicationRecord
  belongs_to :user
  belongs_to :post, counter_cache: true

  validates :post_id, uniqueness: { scope: :user_id }
  validate :not_own_post

  private

  def not_own_post
    errors.add(:base, 'No puedes recomendar tus propias canciones') if post && post.user_id == user_id
  end
end
