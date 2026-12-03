class CommentNotification < ApplicationNotification
  param :post, :comment
  self.dedupe = false

  def kind = :comment
  def message = "ha comentado en «#{post.title}»"
  def url = Rails.application.routes.url_helpers.post_path(post, anchor: 'comentarios')
  def quote = params[:comment]&.content&.truncate(120)
end
