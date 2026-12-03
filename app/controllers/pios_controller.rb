class PiosController < ApplicationController
  PER_PAGE = 20
  PART_FIELDS = %i[body post_id clip_start clip_end track_duration voice_note voice_duration].freeze

  before_action :authenticate_user!, except: %i[show]
  before_action :set_pio, only: %i[show destroy upvote]

  # Inicio: todos los píos, lo más nuevo arriba (sin respuestas ni continuaciones de hilos)
  def index
    @pios = Pio.top_level.recent.with_assets.page(params[:page]).per(PER_PAGE)
    @tab = :todos
    prepare_feed
  end

  # Solo píos de quien sigues (y los tuyos)
  def siguiendo
    ids = current_user.following.pluck(:id) << current_user.id
    @pios = Pio.top_level.where(user_id: ids).recent.with_assets.page(params[:page]).per(PER_PAGE)
    @tab = :siguiendo
    prepare_feed
    render :index
  end

  # La conversación completa: a quién responde, el hilo entero y las respuestas
  def show
    @head = @pio.head || @pio
    @parts = [@head] + @head.thread_parts.with_assets.to_a
    @context = @head.parent
    @replies = Pio.where(parent_id: @parts.map(&:id), thread_id: nil).with_assets.order(:created_at).to_a
    if @head.post_id
      @more = Pio.top_level.where(post_id: @head.post_id).where.not(id: @head.id).recent.with_assets.limit(5).to_a
    end
    load_pio_engagement(@parts + @replies + [@context].compact + @more.to_a)
    return unless user_signed_in?

    # El autor continúa su hilo desde la última parte; los demás responden al pío que están viendo
    @continuing = current_user == @head.user
    @reply_parent = @continuing ? @parts.last : @pio
    @draft = [Pio.new]
  end

  # Página para escribir un pío; ?cancion=slug&t=84 lo abre citando esa canción en ese segundo
  def new
    post = Post.friendly.find(params[:cancion]) if params[:cancion].present?
    @draft = [Pio.new(post: post, clip_start: (params[:t].to_f if post && params[:t].present?))]
  end

  # Publica uno o varios píos: si son varios, forman un hilo (cada uno continúa al anterior)
  def create
    @parent = Pio.find_by(id: params[:parent_id]) if params[:parent_id].present?
    @draft = part_params.map do |attrs|
      pio = current_user.pios.new(attrs)
      pio.post_id = nil if pio.post_id.present? && !Post.exists?(pio.post_id)
      pio
    end
    @draft = [current_user.pios.new] if @draft.empty?

    if @draft.all?(&:valid?)
      Pio.transaction do
        @draft.inject(@parent) do |previous, pio|
          pio.parent = previous
          pio.save!
          pio
        end
      end
      notify_created(@draft)
      redirect_to after_create_path, notice: (@draft.size > 1 ? '¡Hilo publicado!' : '¡Pío publicado!'), status: :see_other
    else
      render :new, status: :unprocessable_entity
    end
  end

  def destroy
    if @pio.user == current_user
      back = @pio.thread_id ? pio_path(@pio.thread_id) : (@pio.parent_id ? pio_path(@pio.parent_id) : authenticated_root_path)
      @pio.destroy
      redirect_to back, notice: 'Pío eliminado.', status: :see_other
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
    @draft = [Pio.new]
    @trending_sidebar = Post.trending.with_assets.limit(5)
  end

  def set_pio
    @pio = Pio.find(params[:id])
  end

  # pios[0][body], pios[1][body]… en el orden en que se escribieron
  def part_params
    parts = params[:pios]
    return [] unless parts.respond_to?(:keys)

    parts.keys.sort_by(&:to_i).first(Pio::MAX_THREAD_PARTS).map { |k| parts[k].permit(*PART_FIELDS) }
  end

  def notify_created(pios)
    first = pios.first
    ReplyNotification.notify(recipient: @parent.user, actor: current_user, pio: first) if first.reply?
    pios.select(&:post).each do |pio|
      QuoteNotification.notify(recipient: pio.post.user, actor: current_user, post: pio.post, pio: pio)
    end
  end

  def after_create_path
    first = @draft.first
    return pio_path(@parent, anchor: "pio_#{first.id}") if @parent

    params[:return_to].presence_in([authenticated_root_path, siguiendo_pios_path]) || pio_path(first)
  end
end
