class UsersController < ApplicationController
  before_action :authenticate_user!, except: %i[profile pios likes recommended following followers]
  before_action :set_user, only: %i[profile pios likes recommended following followers]
  before_action :set_current_user, only: %i[edit update destroy]

  def profile
    @posts = @user.posts.recent.with_assets.page(params[:page]).per(12)
    @tab = :tracks
    load_profile_stats
    load_engagement(@posts)
  end

  def likes
    @posts = @user.liked_posts.with_assets.page(params[:page]).per(12)
    @tab = :likes
    load_profile_stats
    load_engagement(@posts)
    render :profile
  end

  def pios
    @pios = @user.pios.where(thread_id: nil).recent.with_assets.page(params[:page]).per(20)
    @tab = :pios
    load_profile_stats
    load_pio_engagement(@pios)
    render :profile
  end

  def recommended
    @posts = @user.recommended_posts.with_assets.page(params[:page]).per(12)
    @tab = :recommended
    load_profile_stats
    load_engagement(@posts)
    render :profile
  end

  def liked_posts
    redirect_to profile_likes_path(current_user)
  end

  def following
    @people = @user.following.includes(user_photo_attachment: :blob)
    @title = 'Siguiendo'
    render :people
  end

  def followers
    @people = @user.followers.includes(user_photo_attachment: :blob)
    @title = 'Seguidores'
    render :people
  end

  def edit; end

  def update
    attrs = user_params.to_h.reject { |k, v| %w[user_photo cover].include?(k) && v.blank? }
    if @user.update(attrs)
      redirect_to profile_path(@user), notice: 'Perfil actualizado.', status: :see_other
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    user = current_user
    sign_out(user)
    user.destroy
    redirect_to root_path, notice: 'Tu cuenta se ha eliminado. ¡Esperamos volver a verte!', status: :see_other
  end

  private

  def load_profile_stats
    @total_likes = @user.total_likes
    @total_plays = @user.total_plays
  end

  def set_user
    @user = User.find(params[:id])
  end

  # Solo se puede editar o borrar la propia cuenta
  def set_current_user
    @user = current_user
    return if params[:id].to_s == current_user.id.to_s

    redirect_to edit_user_path(current_user), status: :see_other
  end

  def user_params
    params.require(:user).permit(:name, :bio, :user_photo, :cover)
  end
end
