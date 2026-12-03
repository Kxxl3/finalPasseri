# Publicación corta estilo tuit que puede llevar un fragmento de una canción de Passeri.
#
# Conversaciones:
#   * Una respuesta es un pío con `parent` de otra persona.
#   * Un hilo es una cadena de píos de la misma persona: cada parte apunta con
#     `thread_id` al primer pío (la cabeza del hilo). Al reproducirlo, los
#     fragmentos suenan uno detrás de otro: es la «lista» de Passeri, pero contada.
class Pio < ApplicationRecord
  MAX_LENGTH = 280
  CLIP_MIN = 5
  CLIP_MAX = 30
  MAX_THREAD_PARTS = 10
  VOICE_MAX = 60 # segundos
  VOICE_MAX_SIZE = 5.megabytes
  # Chrome y Firefox graban webm (que a veces se detecta como vídeo), Safari mp4
  VOICE_TYPES = %w[video/webm video/mp4 application/ogg].freeze

  acts_as_votable

  belongs_to :user
  belongs_to :post, optional: true, counter_cache: true
  belongs_to :parent, class_name: 'Pio', optional: true
  belongs_to :thread_head, class_name: 'Pio', foreign_key: :thread_id, optional: true,
                           counter_cache: :thread_parts_count, inverse_of: :thread_parts
  has_many :thread_parts, -> { order(:created_at, :id) }, class_name: 'Pio', foreign_key: :thread_id,
                                                           inverse_of: :thread_head
  has_many :replies, -> { where(thread_id: nil).order(:created_at) }, class_name: 'Pio', foreign_key: :parent_id
  has_many :related_notifications, class_name: 'Notification', dependent: :delete_all
  has_one_attached :voice_note

  validates :body, presence: { unless: :voice? }, length: { maximum: MAX_LENGTH }
  validate :valid_voice_note
  validate :valid_clip

  before_validation :link_thread, on: :create
  before_destroy :unlink_conversation, prepend: true

  scope :recent, -> { order(created_at: :desc) }
  # Lo que sale en los feeds: ni respuestas ni continuaciones de un hilo
  scope :top_level, -> { where(parent_id: nil, thread_id: nil) }
  scope :with_assets, lambda {
    includes(user: { user_photo_attachment: :blob }, parent: :user, voice_note_attachment: :blob,
             post: [{ user: { user_photo_attachment: :blob } }, { file_attachment: :blob }, { photo_attachment: :blob }])
  }

  def clip?
    post.present? && clip_start.present? && clip_end.present?
  end

  def clip_length
    clip_end - clip_start if clip?
  end

  # Es el primer pío de un hilo con más partes
  def thread?
    thread_id.nil? && thread_parts_count.positive?
  end

  def voice?
    voice_note.attached?
  end

  def reply?
    parent_id.present? && thread_id.nil?
  end

  # El primer pío de la conversación a la que pertenece (él mismo si no es parte de un hilo)
  def head
    thread_id ? thread_head : self
  end

  private

  def link_thread
    self.thread_id = parent && parent.user_id == user_id ? (parent.thread_id || parent.id) : nil
  end

  def unlink_conversation
    replies.each(&:destroy)
    if thread_id.nil?
      # Borrar el primer pío borra el hilo entero
      thread_parts.each(&:destroy)
    else
      # Borrar una parte del medio «cose» el hilo: lo que venía detrás cuelga de la anterior
      Pio.where(parent_id: id).update_all(parent_id: parent_id)
    end
  end

  def valid_voice_note
    return unless voice?

    blob = voice_note.blob
    unless blob.content_type.to_s.start_with?('audio/') || VOICE_TYPES.include?(blob.content_type)
      errors.add(:voice_note, 'debe ser un archivo de audio')
    end
    errors.add(:voice_note, 'no puede pesar más de 5 MB') if blob.byte_size > VOICE_MAX_SIZE
    errors.add(:voice_note, "no puede durar más de #{VOICE_MAX} segundos") if voice_duration.to_f > VOICE_MAX + 1
  end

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
