# Onda real (picos normalizados 0-100, en JSON) y duración de cada canción, sacadas con ffmpeg
class AddWaveformToPosts < ActiveRecord::Migration[6.1]
  def change
    add_column :posts, :waveform, :text
    add_column :posts, :duration, :decimal, precision: 8, scale: 2
  end
end
