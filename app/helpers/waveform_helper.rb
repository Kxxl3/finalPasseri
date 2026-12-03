module WaveformHelper
  WAVE_BARS = 72

  # Forma de onda decorativa y estable para cada canción (no requiere analizar el audio)
  def waveform(post, bars: WAVE_BARS)
    wave_markup(waveform_heights(post, bars))
  end

  # Solo el trozo de la onda que corresponde al fragmento citado en un pío.
  # El relleno de progreso (--progress) se mide sobre el fragmento, no sobre la canción.
  def clip_waveform(pio, bars: 40)
    heights = waveform_heights(pio.post, WAVE_BARS * 4)
    if pio.track_duration.to_f.positive?
      from = ((pio.clip_start.to_f / pio.track_duration.to_f) * heights.size).floor
      to = ((pio.clip_end.to_f / pio.track_duration.to_f) * heights.size).ceil
    else
      from = heights.size / 3
      to = from + heights.size / 6
    end
    slice = heights[from.clamp(0, heights.size - 1)..to.clamp(0, heights.size - 1)].presence || heights
    step = [slice.size / bars.to_f, 1].max
    wave_markup(Array.new([bars, slice.size].min) { |i| slice[(i * step).floor] }, klass: 'wave wave--clip')
  end

  def waveform_heights(post, bars)
    seed = post.id.to_i * 9301 + 49_297
    Array.new(bars) do |i|
      seed = (seed * 9301 + 49_297) % 233_280
      noise = seed / 233_280.0
      envelope = Math.sin(Math::PI * (i + 1) / (bars + 1))**0.6
      (18 + (noise * 0.65 + 0.35) * envelope * 82).round
    end
  end

  def wave_markup(heights, klass: 'wave')
    bar_html = safe_join(heights.map { |h| content_tag(:span, '', class: 'wave__bar', style: "height:#{h}%") })
    content_tag(:div, class: klass, 'data-wave': true, role: 'presentation', title: 'Haz clic para reproducir desde aquí') do
      bar_html + content_tag(:div, bar_html, class: 'wave__fill')
    end
  end

  # 84.5 → "1:24"
  def clock(seconds)
    s = seconds.to_f.floor
    format('%<m>d:%<s>02d', m: s / 60, s: s % 60)
  end

  # Datos del reproductor para un fragmento: suena solo de clip_start a clip_end
  def clip_data(pio)
    track_data(pio.post).merge(
      track_id: "pio-#{pio.id}",
      track_url: pio_path(pio),
      track_play_url: nil,
      clip_start: pio.clip_start.to_f,
      clip_end: pio.clip_end.to_f
    )
  end
end
