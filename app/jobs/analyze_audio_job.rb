# Guarda en la canción su onda real y su duración
class AnalyzeAudioJob < ApplicationJob
  queue_as :default

  def perform(post)
    return unless post.file.attached?

    result = post.file.open { |file| AudioAnalysis.call(file.path) }
    return unless result

    post.update_columns(waveform: result[:peaks].to_json, duration: result[:duration])
  end
end
