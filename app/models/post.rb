class Post < ApplicationRecord
  AUDIO_TYPES = %w[mp3 wav ogg flac m4a aac].freeze
  IMAGE_TYPES = %w[jpg jpeg png gif webp].freeze
  MAX_AUDIO_SIZE = 50.megabytes
  MAX_IMAGE_SIZE = 10.megabytes

  acts_as_votable

  extend FriendlyId
  friendly_id :title, use: :slugged

  belongs_to :user
  has_many :comments, dependent: :destroy
  has_many :recommendations, dependent: :delete_all
  has_many :recommenders, through: :recommendations, source: :user
  has_many :related_notifications, class_name: 'Notification', dependent: :delete_all
  # Píos que citan un fragmento de esta canción (si se borra la canción, el pío queda sin fragmento)
  has_many :pios, dependent: :nullify
  has_one_attached :file
  has_one_attached :photo

  validates :title, presence: true, length: { maximum: 60 }
  validates :file, presence: true
  validates :photo, presence: true
  validate :validar_cancion
  validate :validar_imagen

  scope :recent, -> { order(created_at: :desc) }
  scope :with_assets, -> { includes(:user, file_attachment: :blob, photo_attachment: :blob) }

  # Canciones con más "me gusta" en los últimos días (desempate por reproducciones)
  def self.trending(days: 30)
    left_joins(:votes_for)
      .where('posts.created_at >= ?', days.days.ago)
      .group('posts.id')
      .order(Arel.sql('COUNT(votes.id) DESC, posts.plays_count DESC, posts.created_at DESC'))
  end

  # Feed "Para ti": primero lo recomendado por quien sigue `user` (lo más recientemente
  # recomendado arriba) y después el resto de canciones por fecha. Nunca incluye las suyas.
  # Cada fila trae `recommended_at` (nil si nadie de los que sigue la recomendó).
  def self.for_you(user)
    recs = Recommendation.where(user_id: user.following.select(:id))
                         .group(:post_id)
                         .select('post_id, MAX(created_at) AS recommended_at')
    joins("LEFT JOIN (#{recs.to_sql}) followed_recs ON followed_recs.post_id = posts.id")
      .where.not(user_id: user.id)
      .select('posts.*, followed_recs.recommended_at')
      .order(Arel.sql('followed_recs.recommended_at IS NULL, followed_recs.recommended_at DESC, posts.created_at DESC'))
  end

  # Onda real (0-100) calculada con ffmpeg; nil si aún no se ha analizado
  def peaks
    return @peaks if defined?(@peaks)

    @peaks = waveform.present? ? JSON.parse(waveform) : nil
  rescue JSON::ParserError
    @peaks = nil
  end

  def moment_map
    @moment_map ||= MomentMap.new(self)
  end

  def should_generate_new_friendly_id?
    title_changed? || super
  end

  private

  def validar_cancion
    return unless file.attached?

    unless AUDIO_TYPES.include?(extension_of(file))
      errors.add(:file, "debe ser un archivo de audio (#{AUDIO_TYPES.join(', ')})")
    end
    errors.add(:file, 'no puede pesar más de 50 MB') if file.blob.byte_size > MAX_AUDIO_SIZE
  end

  def validar_imagen
    return unless photo.attached?

    unless IMAGE_TYPES.include?(extension_of(photo))
      errors.add(:photo, "debe ser una imagen (#{IMAGE_TYPES.join(', ')})")
    end
    errors.add(:photo, 'no puede pesar más de 10 MB') if photo.blob.byte_size > MAX_IMAGE_SIZE
  end

  def extension_of(attachment)
    File.extname(attachment.blob.filename.to_s).delete('.').downcase
  end
end
