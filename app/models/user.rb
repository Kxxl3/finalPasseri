class User < ApplicationRecord
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable, :omniauthable,
         omniauth_providers: [:google_oauth2]

  followability
  acts_as_voter

  has_many :posts, dependent: :destroy
  has_many :comments, dependent: :destroy
  has_many :pios, dependent: :destroy
  has_many :recommendations, dependent: :destroy
  has_many :recommended_posts, -> { order('recommendations.created_at DESC') },
           through: :recommendations, source: :post
  has_one_attached :user_photo
  has_one_attached :cover
  has_many :notifications, as: :recipient, dependent: :delete_all
  has_many :caused_notifications, class_name: 'Notification', foreign_key: :actor_id, dependent: :delete_all

  validates :name, length: { maximum: 40 }
  validates :bio, length: { maximum: 160 }
  validate :strong_password, on: :create
  validate :validar_imagenes

  before_save :set_default_name

  def self.from_omniauth(access_token)
    user = User.find_or_initialize_by(email: access_token.info.email)
    user.password = Devise.friendly_token[0, 20] + 'Aa' if user.new_record?
    user.name = access_token.info.name if user.name.blank?
    user.uid = access_token.uid
    user.provider = access_token.provider
    user.save
    user
  end

  def self.search(query)
    term = "%#{sanitize_sql_like(query.to_s.strip)}%"
    where('users.name LIKE :t OR users.email LIKE :t', t: term)
  end

  def display_name
    name.presence || email.split('@').first
  end

  def handle
    "@#{display_name.parameterize(separator: '_').presence || id}"
  end

  def total_likes
    ActsAsVotable::Vote.where(votable_type: 'Post', votable_id: posts.select(:id), vote_flag: true).count
  end

  def total_plays
    posts.sum(:plays_count)
  end

  def liked_posts
    Post.joins(:votes_for)
        .where(votes: { voter_id: id, voter_type: 'User', vote_flag: true })
        .order('votes.created_at DESC')
  end

  private

  def set_default_name
    self.name = email.split('@').first if name.blank?
  end

  def strong_password
    return if password.blank?

    unless password.match?(/[A-Z]/) && password.match?(/[a-z]/)
      errors.add(:password, 'debe contener al menos una mayúscula y una minúscula')
    end
  end

  def validar_imagenes
    { user_photo: 'La foto de perfil', cover: 'La portada' }.each do |attr, label|
      att = public_send(attr)
      next unless att.attached?

      ext = File.extname(att.blob.filename.to_s).delete('.').downcase
      errors.add(attr, "#{label} debe ser una imagen") unless Post::IMAGE_TYPES.include?(ext)
      errors.add(attr, "#{label} no puede pesar más de 10 MB") if att.blob.byte_size > Post::MAX_IMAGE_SIZE
    end
  end
end
