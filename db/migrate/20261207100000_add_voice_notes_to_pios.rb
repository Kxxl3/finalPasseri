# Notas de voz: el audio va en ActiveStorage (voice_note); aquí solo la duración,
# porque los navegadores graban webm sin duración en la cabecera.
class AddVoiceNotesToPios < ActiveRecord::Migration[6.1]
  def change
    add_column :pios, :voice_duration, :decimal, precision: 6, scale: 2
  end
end
