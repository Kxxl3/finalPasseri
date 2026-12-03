class SearchController < ApplicationController
  before_action :authenticate_user!

  def index
    @query = params[:q].to_s.strip
    return if @query.blank?

    @users = User.search(@query).includes(user_photo_attachment: :blob).limit(12)
    @posts = Post.where('posts.title LIKE ?', "%#{Post.sanitize_sql_like(@query)}%")
                 .recent.with_assets.limit(24)
    load_engagement(@posts)
  end
end
