class CommentsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_post

  def create
    @comment = @post.comments.new(comment_params.merge(user: current_user))
    if @comment.save
      CommentNotification.notify(recipient: @post.user, actor: current_user, post: @post, comment: @comment)
      redirect_to post_path(@post, anchor: 'comentarios'), status: :see_other
    else
      redirect_to post_path(@post, anchor: 'comentarios'),
                  alert: @comment.errors.full_messages.to_sentence, status: :see_other
    end
  end

  def destroy
    comment = @post.comments.find(params[:id])
    if comment.user == current_user || @post.user == current_user
      comment.destroy
      redirect_to post_path(@post, anchor: 'comentarios'), notice: 'Comentario eliminado.', status: :see_other
    else
      redirect_to post_path(@post), alert: 'No puedes eliminar este comentario.', status: :see_other
    end
  end

  private

  def set_post
    @post = Post.friendly.find(params[:post_id])
  end

  def comment_params
    params.require(:comment).permit(:content)
  end
end
