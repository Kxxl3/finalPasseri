module WaveformHelper
  WAVE_BARS = 72

  # Forma de onda de una canción: la real si ya se analizó el audio, si no una decorativa estable.
  # Con `moments` (un MomentMap) cada barra se tiñe según lo citada que está esa parte.
  def waveform(post, bars: WAVE_BARS, moments: nil)
    heat = moments&.any? ? moments.heat : nil
    marker = moments&.any? ? moment_marker(moments) : nil
    wave_markup(waveform_heights(post, bars), heat: heat, extra: marker,
                klass: heat ? 'wave wave--heat' : 'wave')
  end

  # Corchete sobre la onda que señala el momento más citado
  def moment_marker(moments)
    m = moments.moment
    content_tag(:div, class: 'wave__moment', style: "left:#{moments.moment_left}%;width:#{moments.moment_width}%",
                      title: "El momento más citado: #{clock(m.start)} – #{clock(m.finish)}") do
      content_tag(:span, "🔥 #{m.count}", class: 'wave__moment-label')
    end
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
    real = post.peaks
    return resample(real, bars).map { |p| (8 + p * 0.92).round } if real.present?

    seed = post.id.to_i * 9301 + 49_297
    Array.new(bars) do |i|
      seed = (seed * 9301 + 49_297) % 233_280
      noise = seed / 233_280.0
      envelope = Math.sin(Math::PI * (i + 1) / (bars + 1))**0.6
      (18 + (noise * 0.65 + 0.35) * envelope * 82).round
    end
  end

  # Reduce (o estira) la lista de picos a `bars` barras, quedándose con la media de cada tramo
  def resample(values, bars)
    step = values.size / bars.to_f
    Array.new(bars) do |i|
      chunk = values[(i * step).floor...[((i + 1) * step).ceil, (i * step).floor + 1].max]
      chunk.present? ? chunk.sum / chunk.size.to_f : 0
    end
  end

  def wave_markup(heights, klass: 'wave', heat: nil, extra: nil)
    bar = lambda do |h, i|
      style = "height:#{h}%"
      style += ";--heat:#{heat[i]}" if heat && heat[i].to_f.positive?
      content_tag(:span, '', class: 'wave__bar', style: style)
    end
    base = safe_join(heights.each_with_index.map { |h, i| bar.call(h, i) })
    fill = safe_join(heights.map { |h| content_tag(:span, '', class: 'wave__bar', style: "height:#{h}%") })
    content_tag(:div, class: klass, 'data-wave': true, role: 'presentation', title: 'Haz clic para reproducir desde aquí') do
      safe_join([base, content_tag(:div, fill, class: 'wave__fill'), extra].compact)
    end
  end
  # 84.5 → "1:24"
  def clock(seconds)
    s = seconds.to_f.floor
    format('%<m>d:%<s>02d', m: s / 60, s: s % 60)
  end

  # Onda decorativa de una nota de voz: más irregular que la de una canción, como el habla
  def voice_waveform(pio, bars: 44)
    seed = pio.id.to_i * 7919 + 104_729
    heights = Array.new(bars) do
      seed = (seed * 9301 + 49_297) % 233_280
      (20 + (seed / 233_280.0)**1.6 * 80).round
    end
    wave_markup(heights, klass: 'wave wave--voice')
  end

  # Datos del reproductor para una nota de voz
  def voice_data(pio)
    {
      track_id: "voz-#{pio.id}",
      track_src: url_for(pio.voice_note),
      track_title: "Nota de voz de #{pio.user.display_name}",
      track_artist: pio.user.handle,
      track_cover: pio.user.user_photo.attached? ? url_for(pio.user.user_photo) : '',
      track_url: pio_path(pio),
      track_play_url: nil,
      track_duration: pio.voice_duration.to_f.positive? ? pio.voice_duration.to_f : nil
    }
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
