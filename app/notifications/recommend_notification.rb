class RecommendNotification < ApplicationNotification
  param :post

  def kind = :recommend
  def message = "ha recomendado «#{post.title}» a sus seguidores"
end
