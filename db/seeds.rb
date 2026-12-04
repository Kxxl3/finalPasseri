# Datos de ejemplo para desarrollo: `bin/rails db:seed`
# Genera usuarios, canciones (audio WAV sintetizado) y portadas PNG sin depender de archivos externos.
# Todas las cuentas de ejemplo usan la contraseña DEMO_PASSWORD.
require 'zlib'
require 'stringio'

DEMO_PASSWORD = 'Passeri123'.freeze

module SeedMedia
  module_function

  # PNG con degradado diagonal entre dos colores
  def gradient_png(c1, c2, size: 256)
    raw = +''
    size.times do |y|
      raw << "\x00"
      size.times do |x|
        t = (x + y) / (2.0 * (size - 1))
        3.times { |i| raw << (c1[i] + (c2[i] - c1[i]) * t).round.chr }
      end
    end
    chunk = lambda do |type, data|
      [data.bytesize].pack('N') + type + data + [Zlib.crc32(type + data)].pack('N')
    end
    "\x89PNG\r\n\x1A\n".b +
      chunk.call('IHDR', [size, size, 8, 2, 0, 0, 0].pack('NNCCCCC')) +
      chunk.call('IDAT', Zlib::Deflate.deflate(raw.b)) +
      chunk.call('IEND', '')
  end

  # WAV mono de 16 bits con una pequeña melodía
  def melody_wav(notes, seconds: 12, rate: 11_025)
    total = seconds * rate
    per_note = total / notes.size
    samples = Array.new(total) do |i|
      freq = notes[i / per_note] || notes.last
      local = (i % per_note).to_f / per_note
      env = [local * 12, 1].min * (1 - local)**0.6
      v = Math.sin(2 * Math::PI * freq * i / rate) * 0.55 + Math.sin(2 * Math::PI * freq * 2 * i / rate) * 0.15
      (v * env * 20_000).round.clamp(-32_768, 32_767)
    end
    data = samples.pack('s<*')
    'RIFF'.b + [36 + data.bytesize].pack('V') + 'WAVE'.b +
      'fmt '.b + [16, 1, 1, rate, rate * 2, 2, 16].pack('VvvVVvv') +
      'data'.b + [data.bytesize].pack('V') + data
  end

  # «Nota de voz» de ejemplo: sílabas tarareadas con un tono que sube y baja
  def voice_wav(seconds: 5, rate: 8_000)
    syllable = (rate * 0.22).round
    pitch = 150.0
    samples = Array.new(seconds * rate) do |i|
      s = i / syllable
      pos = (i % syllable).to_f / syllable
      pitch = 130 + 40 * Math.sin(s * 1.7) if pos.zero?
      silent = (s % 5 == 4)
      env = silent ? 0 : Math.sin(Math::PI * pos)**0.8
      t = i.to_f / rate
      v = Math.sin(2 * Math::PI * pitch * t) * 0.5 + Math.sin(4 * Math::PI * pitch * t) * 0.25 +
          Math.sin(6 * Math::PI * pitch * t) * 0.12
      (v * env * 14_000).round.clamp(-32_768, 32_767)
    end
    data = samples.pack('s<*')
    'RIFF'.b + [36 + data.bytesize].pack('V') + 'WAVE'.b +
      'fmt '.b + [16, 1, 1, rate, rate * 2, 2, 16].pack('VvvVVvv') +
      'data'.b + [data.bytesize].pack('V') + data
  end
end

# Cada usuario recomienda 2-3 canciones ajenas (se puede ejecutar aunque ya haya datos)
seed_recommendations = lambda do
  return if Recommendation.exists?

  User.find_each do |u|
    Post.where.not(user_id: u.id).order(Arel.sql('RAND()')).limit(rand(2..3)).each do |post|
      u.recommendations.create!(post: post, created_at: rand(1..72).hours.ago)
    end
  end
  puts "  ↻ #{Recommendation.count} recomendaciones"
end

# Genera los avisos de la actividad que ya existe (solo si todavía no hay ninguno)
seed_notifications = lambda do
  return if Notification.exists?

  stamp = ->(time) { Notification.order(:id).last&.update_columns(created_at: time, updated_at: time) }
  Followability::Relationship.where(status: :following, followable_type: 'User').find_each do |rel|
    FollowNotification.notify(recipient: rel.followable, actor: rel.followerable) && stamp.call(rel.created_at)
  end
  ActsAsVotable::Vote.where(votable_type: 'Post', vote_flag: true).find_each do |v|
    post = v.votable
    LikeNotification.notify(recipient: post.user, actor: v.voter, post: post) && stamp.call(v.created_at)
  end
  Recommendation.includes(:post, :user).find_each do |r|
    RecommendNotification.notify(recipient: r.post.user, actor: r.user, post: r.post) && stamp.call(r.created_at)
  end
  Comment.includes(:post, :user).find_each do |c|
    CommentNotification.notify(recipient: c.post.user, actor: c.user, post: c.post, comment: c) && stamp.call(c.created_at)
  end
  # Lo de hace más de dos días se da por leído
  Notification.where('created_at < ?', 2.days.ago).update_all(read_at: Time.current)
  puts "  🔔 #{Notification.count} notificaciones"
end

# Píos de ejemplo, varios citando un fragmento de una canción (las de ejemplo duran 12 s)
seed_pios = lambda do
  return if Pio.exists?

  texts = [
    'Este momento me pone los pelos de punta 🙌',
    'Escuchad lo que pasa justo aquí. No puedo dejar de ponerlo.',
    'El arranque de esta canción es otra cosa',
    'Si solo vas a escuchar 10 segundos hoy, que sean estos',
    'Ese cambio de acorde… 🤯',
    'Banda sonora oficial de mi lunes',
    'Alguien más lleva toda la semana con esto en bucle?',
    'Lo que daría por escuchar esto en directo'
  ]
  plain = ['Buscando música nueva para el finde, ¿recomendaciones?', 'Hoy toca sesión de estudio. Auriculares puestos 🎧',
           'Subiendo algo nuevo esta semana, atentos 👀']
  users = User.all.to_a
  posts = Post.includes(:user).to_a
  texts.each_with_index do |body, i|
    post = posts.sample
    author = (users - [post.user]).sample
    start = rand(0.0..5.0).round(1)
    pio = author.pios.create!(body: body, post: post, clip_start: start, clip_end: (start + rand(5..7)).round(1),
                              track_duration: 12, created_at: (i * 5 + rand(1..4)).hours.ago)
    QuoteNotification.notify(recipient: post.user, actor: author, post: post, pio: pio)
    Notification.order(:id).last&.update_columns(created_at: pio.created_at, updated_at: pio.created_at)
    users.sample(rand(0..4)).each { |u| pio.upvote_by(u) unless u == author }
  end
  plain.each_with_index do |body, i|
    users.sample.pios.create!(body: body, created_at: (i * 9 + 3).hours.ago)
  end
  puts "  💬 #{Pio.count} píos"
end

# Hilos (varios píos seguidos de la misma persona, cada uno con su fragmento) y respuestas
seed_threads = lambda do
  return if Pio.where.not(parent_id: nil).exists?

  users = User.all.to_a
  posts = Post.includes(:user).to_a
  threads = [
    ['Mis 3 momentos favoritos de la semana 🧵', 'El primero: este arranque, sin más.',
     'Segundo: cuando entra la melodía principal 🔥', 'Y para cerrar, este final. ¿Cuál os quedáis?'],
    ['Hilo para los que empezáis a producir: escuchad cómo se construye una canción en 3 pasos 👇',
     'Paso 1: una idea sencilla que se repite.', 'Paso 2: variación sobre la misma idea.']
  ]
  replies = ['¡Qué buena selección!', 'Me quedo con el segundo, sin duda', 'Guardado para escucharlo luego 🎧',
             'No conocía esta canción, gracias por compartir', '100% de acuerdo']
  threads.each_with_index do |texts, t|
    author = users.sample
    time = (30 + t * 20).hours.ago
    previous = nil
    texts.each_with_index do |body, i|
      post = (posts.reject { |p| p.user == author }).sample
      start = rand(0.0..5.0).round(1)
      previous = author.pios.create!(body: body, parent: previous, post: (i.zero? && t == 1 ? nil : post),
                                     clip_start: (i.zero? && t == 1 ? nil : start),
                                     clip_end: (i.zero? && t == 1 ? nil : (start + rand(5..7)).round(1)),
                                     track_duration: 12, created_at: time + i.minutes)
    end
    head = previous.head
    (users - [author]).sample(2).each_with_index do |u, i|
      reply = u.pios.create!(body: replies.sample, parent: head.thread_parts.to_a.sample || head,
                             created_at: time + (2 + i).hours)
      ReplyNotification.notify(recipient: author, actor: u, pio: reply)
      Notification.order(:id).last&.update_columns(created_at: reply.created_at, updated_at: reply.created_at)
    end
  end
  # Algunas respuestas a píos sueltos
  Pio.top_level.where(thread_parts_count: 0).order('RAND()').limit(3).each do |pio|
    u = (users - [pio.user]).sample
    reply = u.pios.create!(body: replies.sample, parent: pio, created_at: pio.created_at + 1.hour)
    ReplyNotification.notify(recipient: pio.user, actor: u, pio: reply)
  end
  puts "  🧵 #{Pio.where('thread_parts_count > 0').count} hilos y #{Pio.where.not(parent_id: nil).where(thread_id: nil).count} respuestas"
end

# Onda real y duración de las canciones que aún no la tienen (necesita ffmpeg)
seed_waveforms = lambda do
  pending = Post.where(waveform: nil)
  return if pending.none?

  pending.find_each { |post| AnalyzeAudioJob.perform_now(post) }
  puts "  〰️  #{Post.where.not(waveform: nil).count} ondas reales calculadas"
end

# Algunas respuestas con nota de voz
seed_voice_notes = lambda do
  return if Pio.joins(:voice_note_attachment).exists?

  users = User.all.to_a
  texts = ['Os lo explico mejor por audio 👇', '', 'Mi opinión en 10 segundos:']
  Pio.top_level.order(created_at: :desc).limit(6).to_a.sample(3).each_with_index do |pio, i|
    author = (users - [pio.user]).sample
    secs = [5, 8, 11][i]
    reply = author.pios.new(body: texts[i], parent: pio, voice_duration: secs, created_at: pio.created_at + 30.minutes)
    reply.voice_note.attach(io: StringIO.new(SeedMedia.voice_wav(seconds: secs)), filename: 'nota-de-voz.wav',
                            content_type: 'audio/wav')
    reply.save!
    ReplyNotification.notify(recipient: pio.user, actor: author, pio: reply)
  end
  puts "  🎙️ #{Pio.joins(:voice_note_attachment).count} notas de voz"
end

if Post.exists?
  puts 'Ya hay canciones; no se generan canciones de ejemplo.'
  seed_recommendations.call
  seed_notifications.call
  seed_pios.call
  seed_threads.call
  seed_voice_notes.call
  seed_waveforms.call
  return
end

palette = [
  [[124, 92, 255], [255, 95, 162]], [[0, 201, 167], [0, 92, 151]], [[255, 153, 0], [255, 60, 90]],
  [[40, 40, 70], [120, 200, 255]], [[255, 210, 0], [255, 100, 30]], [[30, 220, 120], [20, 80, 160]],
  [[200, 80, 255], [40, 20, 90]], [[255, 120, 120], [120, 40, 160]]
]
scale = [261.6, 293.7, 329.6, 392.0, 440.0, 523.3, 587.3, 659.3]

artists = [
  { name: 'Luna Valdés', email: 'luna@passeri.test', bio: 'Indie pop desde Valencia. Canciones para atardeceres.' },
  { name: 'Marco Ríos', email: 'marco@passeri.test', bio: 'Productor lo-fi. Beats para estudiar y no estudiar.' },
  { name: 'Nerea Sound', email: 'nerea@passeri.test', bio: 'Electrónica melódica y sintes analógicos.' },
  { name: 'Los Gorriones', email: 'gorriones@passeri.test', bio: 'Banda de garage rock. Ruido con cariño.' }
]
titles = [
  'Noches de verano', 'Café a las 3am', 'Ciudad de neón', 'Marea alta', 'Polvo de estrellas',
  'Kilómetro cero', 'Lluvia en Gran Vía', 'Ruido blanco', 'Despegue', 'Azul eléctrico', 'Domingo lento', 'Última parada'
]

seed_user = lambda do |attrs|
  User.find_or_create_by!(email: attrs[:email]) do |u|
    u.assign_attributes(attrs.merge(password: DEMO_PASSWORD, password_confirmation: DEMO_PASSWORD))
  end
end
users = artists.map { |a| seed_user.call(a) }
demo = seed_user.call(name: 'Demo', email: 'demo@passeri.test', bio: 'Cuenta de pruebas.')

titles.each_with_index do |title, i|
  user = users[i % users.size]
  colors = palette[i % palette.size]
  notes = Array.new(8) { |n| scale[(i * 3 + n * (i % 3 + 2)) % scale.size] }
  post = user.posts.new(title: title, created_at: (titles.size - i).days.ago + rand(0..600).minutes,
                        plays_count: rand(5..900))
  post.file.attach(io: StringIO.new(SeedMedia.melody_wav(notes)), filename: "#{title.parameterize}.wav", content_type: 'audio/wav')
  post.photo.attach(io: StringIO.new(SeedMedia.gradient_png(*colors)), filename: "#{title.parameterize}.png", content_type: 'image/png')
  post.save!
  puts "  ♪ #{title} — #{user.name}"
end

users.each_with_index do |u, i|
  u.cover.attach(io: StringIO.new(SeedMedia.gradient_png(*palette[(i + 3) % palette.size], size: 128)),
                 filename: "cover-#{u.id}.png", content_type: 'image/png')
end

# Seguidores, "me gusta" y comentarios para que la app no parezca vacía
everyone = users + [demo]
everyone.each do |u|
  (everyone - [u]).sample(2).each do |other|
    u.send_follow_request_to(other)
    other.accept_follow_request_of(u)
  end
end
comments = ['¡Temazo! 🔥', 'Me encanta la producción', 'En bucle desde ayer', 'Esto merece más escuchas', 'Qué buen rollo transmite']
Post.find_each do |post|
  everyone.sample(rand(1..4)).each { |u| post.upvote_by(u) }
  (everyone - [post.user]).sample(rand(0..2)).each { |u| post.comments.create!(user: u, content: comments.sample) }
end

seed_recommendations.call
seed_notifications.call
seed_pios.call
seed_threads.call
seed_voice_notes.call
seed_waveforms.call

puts "Listo: #{User.count} usuarios, #{Post.count} canciones. Entra con demo@passeri.test / #{DEMO_PASSWORD}"
