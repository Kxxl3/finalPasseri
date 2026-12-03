class LikeNotification < ApplicationNotification
  param :post

  def kind = :like
  def message = "le ha gustado «#{post.title}»"
end
