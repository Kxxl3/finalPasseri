class PostsController < ApplicationController
  PER_PAGE = 12

  before_action :authenticate_user!
  before_action :set_post, only: %i[show edit update destroy upvote recommend play]
  before_action :authorize_owner!, only: %i[edit update destroy]

  # Recomendaciones de quien sigues primero, luego lo más reciente (sin tus canciones)
  def para_ti
    @posts = Post.for_you(current_user).with_assets.page(params[:page]).per(PER_PAGE)
    load_feed_extras
    load_followed_recommenders(@posts)
  end

  def seguidos
    @posts = Post.where(user_id: current_user.following.select(:id))
                 .recent.with_assets.page(params[:page]).per(PER_PAGE)
    load_feed_extras
  end

  def tendencias
    @posts = Post.trending.with_assets.page(params[:page]).per(PER_PAGE)
    load_feed_extras
  end

  def show
    @comments = @post.comments.recent.includes(user: { user_photo_attachment: :blob })
    @comment = Comment.new
    @more_from_artist = @post.user.posts.where.not(id: @post.id).recent.with_assets.limit(4)
    load_engagement([@post] + @more_from_artist.to_a)
  end

  def new
    @post = Post.new
  end

  def create
    @post = current_user.posts.new(post_params)
    if @post.save
      redirect_to post_path(@post), notice: 'Canción publicada. ¡Ya puede escucharla todo el mundo!'
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit; end

  def update
    attrs = post_params.to_h.reject { |k, v| %w[file photo].include?(k) && v.blank? }
    if @post.update(attrs)
      redirect_to post_path(@post), notice: 'Canción actualizada.'
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @post.destroy
    redirect_to profile_path(current_user), notice: 'Canción eliminada.', status: :see_other
  end

  def upvote
    if current_user.voted_up_on?(@post)
      @post.unvote_by(current_user)
    else
      @post.upvote_by(current_user)
    end
    load_engagement([@post])

    respond_to do |format|
      format.turbo_stream
      format.html { redirect_back fallback_location: post_path(@post), status: :see_other }
    end
  end

  # Recomendar / dejar de recomendar una canción a tus seguidores
  def recommend
    existing = current_user.recommendations.find_by(post: @post)
    if existing
      existing.destroy
    else
      rec = current_user.recommendations.create(post: @post)
      flash.now[:alert] = rec.errors.full_messages.to_sentence if rec.errors.any?
    end
    @post.reload
    load_engagement([@post])

    respond_to do |format|
      format.turbo_stream
      format.html { redirect_back fallback_location: post_path(@post), alert: flash.now[:alert], status: :see_other }
    end
  end

  # Suma una reproducción (lo llama el reproductor al empezar a sonar una canción)
  def play
    Post.where(id: @post.id).update_all('plays_count = plays_count + 1')
    head :no_content
  end

  private

  def load_feed_extras
    load_engagement(@posts)
    @suggested_users = User.where.not(id: current_user.following.select(:id))
                           .where.not(id: current_user.id)
                           .joins(:posts).group('users.id')
                           .order(Arel.sql('COUNT(posts.id) DESC'))
                           .includes(user_photo_attachment: :blob)
                           .limit(5)
    @trending_sidebar = Post.trending.with_assets.limit(5) unless action_name == 'tendencias'
  end

  def set_post
    @post = Post.friendly.find(params[:id])
  end

  def authorize_owner!
    return if @post.user == current_user

    redirect_to post_path(@post), alert: 'Solo el autor puede modificar esta canción.', status: :see_other
  end

  def post_params
    params.require(:post).permit(:title, :file, :photo)
  end
end
