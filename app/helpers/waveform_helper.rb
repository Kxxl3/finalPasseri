module WaveformHelper
  # Forma de onda decorativa y estable para cada canción (no requiere analizar el audio)
  def waveform(post, bars: 72)
    seed = post.id.to_i * 9301 + 49_297
    heights = Array.new(bars) do |i|
      seed = (seed * 9301 + 49_297) % 233_280
      noise = seed / 233_280.0
      envelope = Math.sin(Math::PI * (i + 1) / (bars + 1))**0.6
      (18 + (noise * 0.65 + 0.35) * envelope * 82).round
    end
    bar_html = safe_join(heights.map { |h| content_tag(:span, '', class: 'wave__bar', style: "height:#{h}%") })
    content_tag(:div, class: 'wave', 'data-wave': true, role: 'presentation', title: 'Haz clic para reproducir desde aquí') do
      bar_html + content_tag(:div, bar_html, class: 'wave__fill')
    end
  end
end
