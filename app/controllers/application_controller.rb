class ApplicationController < ActionController::Base
  before_action :configure_permitted_parameters, if: :devise_controller?

  rescue_from ActiveRecord::RecordNotFound do
    render 'errors/not_found', status: :not_found, layout: user_signed_in? ? 'application' : 'devise'
  end

  helper_method :liked?, :likes_count

  protected

  # Precarga los "me gusta" de una lista de canciones para evitar N+1 en las vistas
  def load_engagement(posts)
    ids = posts.map(&:id)
    votes = ActsAsVotable::Vote.where(votable_type: 'Post', votable_id: ids, vote_flag: true)
    @like_counts = votes.group(:votable_id).count
    @liked_ids = current_user ? votes.where(voter_type: 'User', voter_id: current_user.id).pluck(:votable_id).to_set : Set.new
  end

  def liked?(post)
    return @liked_ids.include?(post.id) if @liked_ids

    current_user&.voted_up_on?(post)
  end

  def likes_count(post)
    return @like_counts.fetch(post.id, 0) if @like_counts

    post.get_upvotes.size
  end

  def configure_permitted_parameters
    devise_parameter_sanitizer.permit(:sign_up, keys: [:name])
  end

  def after_sign_in_path_for(resource)
    stored_location_for(resource) || para_ti_path
  end
end
