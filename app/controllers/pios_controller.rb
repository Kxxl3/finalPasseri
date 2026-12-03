class PiosController < ApplicationController
  PER_PAGE = 20

  before_action :authenticate_user!, except: %i[show]
  before_action :set_pio, only: %i[show destroy upvote]

  # Inicio: todos los píos, lo más nuevo arriba
  def index
    @pios = Pio.recent.with_assets.page(params[:page]).per(PER_PAGE)
    @tab = :todos
    prepare_feed
  end

  # Solo píos de quien sigues (y los tuyos)
  def siguiendo
    ids = current_user.following.pluck(:id) << current_user.id
    @pios = Pio.where(user_id: ids).recent.with_assets.page(params[:page]).per(PER_PAGE)
    @tab = :siguiendo
    prepare_feed
    render :index
  end

  def show
    load_pio_engagement([@pio])
    @more = Pio.where(post_id: @pio.post_id).where.not(id: @pio.id).recent.with_assets.limit(10) if @pio.post_id
    load_pio_engagement([@pio] + @more.to_a) if @more
  end

  # Página para escribir un pío; ?cancion=slug&t=84 lo abre citando esa canción en ese segundo
  def new
    @pio = Pio.new
    @preset_post = Post.friendly.find(params[:cancion]) if params[:cancion].present?
    @preset_start = params[:t].to_f if params[:t].present?
  end

  def create
    @pio = current_user.pios.new(pio_params)
    @pio.post_id = nil if @pio.post_id.present? && !Post.exists?(@pio.post_id)
    if @pio.save
      if @pio.post
        QuoteNotification.notify(recipient: @pio.post.user, actor: current_user, post: @pio.post, pio: @pio)
      end
      redirect_to (params[:return_to].presence_in([authenticated_root_path, siguiendo_pios_path]) || pio_path(@pio)),
                  notice: '¡Pío publicado!', status: :see_other
    else
      @preset_post = @pio.post
      @preset_start = @pio.clip_start&.to_f
      render :new, status: :unprocessable_entity
    end
  end

  def destroy
    if @pio.user == current_user
      @pio.destroy
      redirect_to authenticated_root_path, notice: 'Pío eliminado.', status: :see_other
    else
      redirect_to pio_path(@pio), alert: 'Solo puedes borrar tus píos.', status: :see_other
    end
  end

  def upvote
    if current_user.voted_up_on?(@pio)
      @pio.unvote_by(current_user)
      PioLikeNotification.retract(recipient: @pio.user, actor: current_user, pio: @pio)
    else
      @pio.upvote_by(current_user)
      PioLikeNotification.notify(recipient: @pio.user, actor: current_user, pio: @pio)
    end
    load_pio_engagement([@pio])
    respond_to do |format|
      format.turbo_stream
      format.html { redirect_back fallback_location: pio_path(@pio), status: :see_other }
    end
  end

  # Buscador de canciones para citar (lo usa el compositor)
  def canciones
    q = params[:q].to_s.strip
    scope = Post.with_assets
    scope = scope.joins(:user).where('posts.title LIKE :t OR users.name LIKE :t', t: "%#{Post.sanitize_sql_like(q)}%") if q.present?
    @songs = (q.present? ? scope.recent : scope.order(plays_count: :desc)).limit(8)
    render partial: 'pios/song_results', locals: { songs: @songs, query: q }
  end

  private

  def prepare_feed
    load_pio_engagement(@pios)
    @pio = Pio.new
    @trending_sidebar = Post.trending.with_assets.limit(5)
  end

  def set_pio
    @pio = Pio.find(params[:id])
  end

  def pio_params
    params.require(:pio).permit(:body, :post_id, :clip_start, :clip_end, :track_duration)
  end
end
