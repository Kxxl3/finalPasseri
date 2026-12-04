# Mapa de momentos de una canción: qué partes cita más la gente en sus píos.
#
#   map = MomentMap.new(post)
#   map.heat    # => [0.0, 0.1, ..., 1.0, ...]  intensidad de cada tramo (0-1), uno por barra de la onda
#   map.moment  # => el trozo más citado (start/finish en segundos y cuántos píos lo citan)
class MomentMap
  Moment = Struct.new(:start, :finish, :count) do
    def length = finish - start
  end

  attr_reader :heat, :moment, :total, :length

  def initialize(post, bins: WaveformHelper::WAVE_BARS)
    clips = post.pios.where.not(clip_start: nil).where.not(clip_end: nil)
                .pluck(:clip_start, :clip_end, :track_duration)
                .map { |s, e, d| [s.to_f, e.to_f, d.to_f] }
    @total = clips.size
    @length = post.duration.to_f.positive? ? post.duration.to_f : clips.map(&:last).max.to_f
    @heat = Array.new(bins, 0.0)
    return if clips.empty? || @length <= 0

    counts = Array.new(bins, 0)
    clips.each do |s, e, _|
      from = (s / @length * bins).floor.clamp(0, bins - 1)
      to = ((e / @length * bins).ceil - 1).clamp(from, bins - 1)
      (from..to).each { |i| counts[i] += 1 }
    end
    top = counts.max.to_f
    @heat = counts.map { |c| (c / top).round(2) }

    # El momento: lo que tienen en común los píos que citan el tramo más caliente
    peak = counts.index(counts.max)
    center = (peak + 0.5) * @length / bins
    around = clips.select { |s, e, _| s <= center && e >= center }
    around = clips if around.empty?
    start = median(around.map(&:first))
    finish = median(around.map { |c| c[1] })
    finish = [start + 10, @length].min if finish - start < 3
    @moment = Moment.new(start, finish, around.size)
  end

  def any?
    total.positive?
  end

  # Posición del momento sobre la onda, en %
  def moment_left = (moment.start / length * 100).round(2)
  def moment_width = ((moment.finish - moment.start) / length * 100).round(2)

  private

  def median(values)
    sorted = values.sort
    mid = sorted.size / 2
    sorted.size.odd? ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2.0
  end
end
