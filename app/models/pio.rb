# Publicación corta estilo tuit que puede llevar un fragmento de una canción de Passeri.
class Pio < ApplicationRecord
  MAX_LENGTH = 280
  CLIP_MIN = 5
  CLIP_MAX = 30

  acts_as_votable

  belongs_to :user
  belongs_to :post, optional: true, counter_cache: true
  has_many :related_notifications, class_name: 'Notification', dependent: :delete_all

  validates :body, presence: true, length: { maximum: MAX_LENGTH }
  validate :valid_clip

  scope :recent, -> { order(created_at: :desc) }
  scope :with_assets, lambda {
    includes(user: { user_photo_attachment: :blob },
             post: [{ user: { user_photo_attachment: :blob } }, { file_attachment: :blob }, { photo_attachment: :blob }])
  }

  def clip?
    post.present? && clip_start.present? && clip_end.present?
  end

  def clip_length
    clip_end - clip_start if clip?
  end

  private

  def valid_clip
    return if post_id.blank?

    if clip_start.blank? || clip_end.blank?
      errors.add(:base, 'Elige el fragmento de la canción que quieres citar')
      return
    end
    errors.add(:base, 'El fragmento no puede empezar antes del segundo 0') if clip_start.negative?
    length = clip_end - clip_start
    unless length.between?(CLIP_MIN, CLIP_MAX + 0.5)
      errors.add(:base, "El fragmento debe durar entre #{CLIP_MIN} y #{CLIP_MAX} segundos")
    end
    if track_duration.present? && clip_end > track_duration + 0.5
      errors.add(:base, 'El fragmento se sale del final de la canción')
    end
  end
end
