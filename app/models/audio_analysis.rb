require 'open3'

# Lee un audio con ffmpeg y devuelve su duración y su forma de onda real.
#
#   AudioAnalysis.call('/ruta/cancion.mp3') # => { duration: 184.2, peaks: [12, 40, ...] }
#
# Los picos se calculan sobre audio mono a 4 kHz (de sobra para dibujar la onda)
# y se normalizan de 0 a 100 respecto al punto más alto de la canción.
module AudioAnalysis
  PEAKS = 288
  SAMPLE_RATE = 4_000

  module_function

  def call(path)
    pcm, status = Open3.capture2('ffmpeg', '-v', 'error', '-i', path.to_s, '-ac', '1', '-ar', SAMPLE_RATE.to_s,
                                 '-f', 's16le', '-', binmode: true, err: File::NULL)
    return nil unless status.success? && pcm.bytesize > 2

    samples = pcm.unpack('s<*')
    { duration: (samples.size.to_f / SAMPLE_RATE).round(2), peaks: peaks(samples) }
  rescue Errno::ENOENT # sin ffmpeg instalado
    nil
  end

  # Energía (RMS) de cada tramo: se parece más a lo que se oye que el pico máximo
  def peaks(samples)
    size = [samples.size / PEAKS, 1].max
    levels = Array.new(PEAKS) do |i|
      chunk = samples[i * size, size]
      next 0.0 if chunk.nil? || chunk.empty?

      Math.sqrt(chunk.sum { |s| s * s } / chunk.size.to_f)
    end
    top = levels.max.to_f
    return Array.new(PEAKS, 0) if top.zero?

    levels.map { |l| ((l / top)**0.8 * 100).round }
  end
end
