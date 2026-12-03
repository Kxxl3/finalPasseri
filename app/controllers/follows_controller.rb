class FollowsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_user

  def follow
    unless @user == current_user || current_user.following?(@user)
      current_user.send_follow_request_to(@user)
      @user.accept_follow_request_of(current_user)
      FollowNotification.notify(recipient: @user, actor: current_user)
    end
    respond
  end

  def unfollow
    if current_user.following?(@user)
      current_user.unfollow(@user)
      FollowNotification.retract(recipient: @user, actor: current_user)
    end
    respond
  end

  private

  def respond
    respond_to do |format|
      format.turbo_stream { render 'follows/update' }
      format.html { redirect_back fallback_location: profile_path(@user), status: :see_other }
    end
  end

  def set_user
    @user = User.find(params[:id])
  end
end
