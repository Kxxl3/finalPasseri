class ApplicationController < ActionController::Base
  before_action :configure_permitted_parameters, if: :devise_controller?
  before_action :remember_public_page

  rescue_from ActiveRecord::RecordNotFound do
    render 'errors/not_found', status: :not_found, layout: 'application'
  end

  helper_method :liked?, :likes_count, :recommended?, :recommenders_for, :pio_liked?, :pio_likes_count, :pio_replies_count

  protected

  # Igual que load_engagement pero para píos
  def load_pio_engagement(pios)
    votes = ActsAsVotable::Vote.where(votable_type: 'Pio', votable_id: pios.map(&:id), vote_flag: true)
    @pio_like_counts = votes.group(:votable_id).count
    @pio_liked_ids = current_user ? votes.where(voter_type: 'User', voter_id: current_user.id).pluck(:votable_id).to_set : Set.new
    # Respuestas de otras personas a toda la conversación (el pío y, si es un hilo, sus partes)
    conversation = Arel.sql('COALESCE(parents.thread_id, parents.id)')
    @pio_reply_counts = Pio.joins('INNER JOIN pios parents ON parents.id = pios.parent_id')
                           .where(pios: { thread_id: nil })
                           .where(conversation.to_s + ' IN (?)', pios.map(&:id).presence || [0])
                           .group(conversation).count
  end

  def pio_replies_count(pio)
    @pio_reply_counts ? @pio_reply_counts.fetch(pio.id, 0) : pio.replies.count
  end

  def pio_liked?(pio)
    return @pio_liked_ids.include?(pio.id) if @pio_liked_ids

    current_user&.voted_up_on?(pio)
  end

  def pio_likes_count(pio)
    @pio_like_counts ? @pio_like_counts.fetch(pio.id, 0) : pio.get_upvotes.size
  end

  # Precarga "me gusta" y recomendaciones de una lista de canciones para evitar N+1 en las vistas
  def load_engagement(posts)
    ids = posts.map(&:id)
    votes = ActsAsVotable::Vote.where(votable_type: 'Post', votable_id: ids, vote_flag: true)
    @like_counts = votes.group(:votable_id).count
    @liked_ids = current_user ? votes.where(voter_type: 'User', voter_id: current_user.id).pluck(:votable_id).to_set : Set.new
    @recommended_ids = current_user ? current_user.recommendations.where(post_id: ids).pluck(:post_id).to_set : Set.new
  end

  # Quién de las personas que sigue el usuario ha recomendado cada canción (más reciente primero)
  def load_followed_recommenders(posts)
    recs = Recommendation.where(post_id: posts.map(&:id), user_id: current_user.following.select(:id))
                         .includes(user: { user_photo_attachment: :blob })
                         .order(created_at: :desc)
    @followed_recommenders = recs.group_by(&:post_id).transform_values { |list| list.map(&:user) }
  end

  def liked?(post)
    return @liked_ids.include?(post.id) if @liked_ids

    current_user&.voted_up_on?(post)
  end

  def likes_count(post)
    return @like_counts.fetch(post.id, 0) if @like_counts

    post.get_upvotes.size
  end

  def recommended?(post)
    return @recommended_ids.include?(post.id) if @recommended_ids

    current_user&.recommendations&.exists?(post_id: post.id)
  end

  def recommenders_for(post)
    @followed_recommenders&.fetch(post.id, []) || []
  end

  def configure_permitted_parameters
    devise_parameter_sanitizer.permit(:sign_up, keys: [:name])
  end

  # Si alguien sin cuenta llega a una canción o perfil compartido y luego inicia sesión
  # o se registra, vuelve a esa misma página.
  def remember_public_page
    return if user_signed_in? || devise_controller? || !request.get? || !request.format.html? || request.xhr?

    store_location_for(:user, request.fullpath)
  end

  def after_sign_in_path_for(resource)
    stored_location_for(resource) || authenticated_root_path
  end
end
