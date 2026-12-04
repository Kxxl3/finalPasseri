namespace :passeri do
  desc 'Calcula la onda real y la duración de las canciones que aún no la tienen (FORCE=1 para todas)'
  task waveforms: :environment do
    scope = ENV['FORCE'] ? Post.all : Post.where(waveform: nil)
    total = scope.count
    scope.find_each.with_index(1) do |post, i|
      AnalyzeAudioJob.perform_now(post)
      puts "#{i}/#{total} #{post.title}: #{post.reload.duration ? "#{post.duration.to_f}s" : 'no se pudo leer'}"
    end
  end
end
