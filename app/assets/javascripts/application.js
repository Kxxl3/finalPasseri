// Passeri — interacciones de la interfaz.
// Turbo se carga aparte (módulo ES). Este archivo se ejecuta una sola vez por sesión
// de navegación y usa delegación de eventos, así que sobrevive a las visitas de Turbo.
(function () {
  'use strict';

  var $ = function (sel, root) { return (root || document).querySelector(sel); };
  var $$ = function (sel, root) { return Array.prototype.slice.call((root || document).querySelectorAll(sel)); };
  var csrf = function () { var m = $('meta[name="csrf-token"]'); return m ? m.content : ''; };

  /* ------------------------------------------------------------------ */
  /* Reproductor global                                                  */
  /* ------------------------------------------------------------------ */
  var Player = {
    queue: [],
    index: -1,
    counted: {},

    get el() { return document.getElementById('player'); },
    get audio() { return document.getElementById('player-audio'); },
    get current() { return this.queue[this.index] || null; },

    init: function () {
      var audio = this.audio;
      if (!audio || audio.dataset.ready) return;
      audio.dataset.ready = '1';

      var vol = parseFloat(localStorage.getItem('passeri:volume'));
      audio.volume = isNaN(vol) ? 0.8 : vol;
      this.syncVolume();

      var self = this;
      audio.addEventListener('play', function () { self.render(); self.countPlay(); });
      audio.addEventListener('pause', function () { self.render(); });
      audio.addEventListener('ended', function () { self.next(true); });
      audio.addEventListener('timeupdate', function () { self.checkClipEnd(); self.progress(); });
      audio.addEventListener('loadedmetadata', function () { self.progress(); });
      audio.addEventListener('volumechange', function () { self.syncVolume(); });

      if ('mediaSession' in navigator) {
        navigator.mediaSession.setActionHandler('play', function () { audio.play(); });
        navigator.mediaSession.setActionHandler('pause', function () { audio.pause(); });
        navigator.mediaSession.setActionHandler('previoustrack', function () { self.prev(); });
        navigator.mediaSession.setActionHandler('nexttrack', function () { self.next(); });
      }
    },

    // Lee las canciones visibles en la página como cola de reproducción
    collectQueue: function (root) {
      var seen = {};
      return $$('[data-track-id]', root).reduce(function (list, node) {
        var id = node.dataset.trackId;
        if (!node.dataset.trackSrc || seen[id] || node.dataset.queue === "off") return list;
        seen[id] = true;
        list.push(Player.trackFrom(node));
        return list;
      }, []);
    },

    trackFrom: function (node) {
      var d = node.dataset;
      return {
        id: d.trackId,
        src: d.trackSrc,
        title: d.trackTitle,
        artist: d.trackArtist,
        cover: d.trackCover,
        url: d.trackUrl,
        playUrl: d.trackPlayUrl,
        clipStart: d.clipStart ? parseFloat(d.clipStart) : null,
        clipEnd: d.clipEnd ? parseFloat(d.clipEnd) : null,
        duration: d.trackDuration ? parseFloat(d.trackDuration) : null
      };
    },

    // Tramo que suena: la canción entera o, en un pío, solo el fragmento citado
    span: function (t) {
      // Las notas de voz grabadas en webm no traen duración: se usa la que se guardó al grabar
      var dur = isFinite(this.audio.duration) && this.audio.duration ? this.audio.duration : ((t && t.duration) || 0);
      if (t && t.clipStart != null && t.clipEnd != null) {
        return { start: t.clipStart, end: dur ? Math.min(t.clipEnd, dur) : t.clipEnd, clip: true };
      }
      return { start: 0, end: dur, clip: false };
    },

    seekRatio: function (ratio) {
      var s = this.span(this.current);
      if (s.end > s.start) this.audio.currentTime = s.start + (s.end - s.start) * ratio;
    },

    playFromNode: function (node, startRatio) {
      var id = node.dataset.trackId;
      var audio = this.audio;
      document.dispatchEvent(new CustomEvent('passeri:player-start'));
      if (this.current && this.current.id === id) {
        if (startRatio != null && audio.duration) { this.seekRatio(startRatio); audio.play(); return; }
        if (audio.paused) this.rewindIfDone();
        audio.paused ? audio.play() : audio.pause();
        return;
      }
      // Dentro de un hilo, la cola son sus fragmentos y suenan seguidos
      var thread = node.closest('[data-thread]');
      this.chain = !!thread;
      this.queue = this.collectQueue(thread);
      this.index = this.queue.findIndex(function (t) { return t.id === id; });
      // Lo que no entra en la cola (el «momento» de una canción) suena solo, sin seguir con nada
      if (this.index < 0) { this.queue = [this.trackFrom(node)]; this.index = 0; }
      this.load(startRatio);
    },

    load: function (startRatio) {
      var t = this.current;
      if (!t) return;
      var audio = this.audio;
      var self = this;
      audio.src = t.src;
      if (startRatio || t.clipStart != null) {
        audio.addEventListener('loadedmetadata', function once() {
          audio.removeEventListener('loadedmetadata', once);
          self.seekRatio(startRatio || 0);
        });
      }
      audio.play().catch(function () {});

      var el = this.el;
      el.classList.add('is-active');
      $('[data-player-title]', el).textContent = t.title;
      $('[data-player-title]', el).href = t.url;
      $('[data-player-artist]', el).textContent = t.artist;
      var art = $('[data-player-art]', el);
      art.innerHTML = t.cover ? '<img alt="" src="' + t.cover + '">' : '';

      if ('mediaSession' in navigator && window.MediaMetadata) {
        navigator.mediaSession.metadata = new MediaMetadata({
          title: t.title, artist: t.artist, album: 'Passeri',
          artwork: t.cover ? [{ src: t.cover, sizes: '512x512' }] : []
        });
      }
      this.render();
      if (this.chain) {
        var node = $('[data-thread] [data-track-id="' + t.id + '"]');
        var item = node && node.closest('.pio');
        if (item) item.scrollIntoView({ block: 'center', behavior: 'smooth' });
      }
    },

    toggle: function () {
      var audio = this.audio;
      if (!this.current) {
        var first = $('[data-track-id]');
        if (first) this.playFromNode(first);
        return;
      }
      if (audio.paused) this.rewindIfDone();
      audio.paused ? audio.play() : audio.pause();
    },

    // Un fragmento que ya terminó vuelve a empezar al darle a play
    rewindIfDone: function () {
      var s = this.span(this.current);
      var now = this.audio.currentTime;
      if (s.clip && (now >= s.end - 0.25 || now < s.start - 0.5)) this.audio.currentTime = s.start;
    },

    // Corta el fragmento al llegar a su final
    checkClipEnd: function () {
      var s = this.span(this.current);
      if (s.clip && s.end && this.audio.currentTime >= s.end) {
        // En un hilo, al acabar un fragmento empieza el siguiente
        if (this.chain && this.index < this.queue.length - 1) { this.next(); return; }
        this.audio.pause();
        this.audio.currentTime = s.end;
      }
    },

    next: function (auto) {
      if (this.index < this.queue.length - 1) { this.index++; this.load(); }
      else if (auto) { this.audio.currentTime = this.span(this.current).start; this.render(); }
    },

    prev: function () {
      var audio = this.audio;
      var s = this.span(this.current);
      if (audio.currentTime > s.start + 3 || this.index <= 0) { audio.currentTime = s.start; return; }
      this.index--; this.load();
    },

    countPlay: function () {
      var t = this.current;
      if (!t || !t.playUrl || this.counted[t.id]) return;
      this.counted[t.id] = true;
      fetch(t.playUrl, { method: 'POST', headers: { 'X-CSRF-Token': csrf() }, credentials: 'same-origin' }).catch(function () {});
    },

    // Marca en la página la canción que suena
    render: function () {
      var t = this.current;
      var playing = t && !this.audio.paused;
      $$('[data-track-id]').forEach(function (node) {
        var isCur = t && node.dataset.trackId === t.id;
        node.classList.toggle('is-current', !!isCur);
        node.classList.toggle('is-playing', !!(isCur && playing));
        if (!isCur) node.style.removeProperty('--progress');
      });
      var el = this.el;
      if (el) el.classList.toggle('is-playing', !!playing);
      var btn = el && $('[data-player-toggle]', el);
      if (btn) {
        btn.classList.toggle('is-playing', !!playing);
        btn.setAttribute('aria-label', playing ? 'Pausar' : 'Reproducir');
      }
      this.progress();
    },

    progress: function () {
      var audio = this.audio, t = this.current;
      if (!audio || !t) return;
      var s = this.span(t);
      var dur = Math.max(s.end - s.start, 0), cur = Math.max((audio.currentTime || 0) - s.start, 0);
      var pct = dur ? Math.min(cur / dur, 1) * 100 : 0;
      var seek = $('[data-player-seek]');
      if (seek && !seek.dataset.dragging) { seek.value = pct; seek.style.setProperty('--val', pct + '%'); }
      var c = $('[data-player-current]'), d = $('[data-player-duration]');
      if (c) c.textContent = fmt(cur);
      if (d) d.textContent = fmt(dur);
      $$('[data-track-id="' + t.id + '"]').forEach(function (n) { n.style.setProperty('--progress', pct + '%'); });
    },

    syncVolume: function () {
      var audio = this.audio, v = $('[data-player-volume]');
      if (!audio || !v) return;
      var pct = audio.muted ? 0 : audio.volume * 100;
      v.value = pct;
      v.style.setProperty('--val', pct + '%');
      var mute = $('[data-player-mute]');
      if (mute) mute.classList.toggle('is-muted', audio.muted || audio.volume === 0);
    }
  };

  function fmt(s) {
    if (!isFinite(s)) s = 0;
    var m = Math.floor(s / 60), r = Math.floor(s % 60);
    return m + ':' + (r < 10 ? '0' : '') + r;
  }

  document.addEventListener('click', function (e) {
    var playBtn = e.target.closest('[data-play]');
    if (playBtn) {
      e.preventDefault();
      var node = playBtn.closest('[data-track-id]');
      if (node) Player.playFromNode(node);
      return;
    }
    var wave = e.target.closest('[data-wave]');
    if (wave) {
      var rect = wave.getBoundingClientRect();
      var ratio = Math.min(Math.max((e.clientX - rect.left) / rect.width, 0), 0.99);
      Player.playFromNode(wave.closest('[data-track-id]'), ratio);
      return;
    }
    if (e.target.closest('[data-player-toggle]')) return Player.toggle();
    if (e.target.closest('[data-player-next]')) return Player.next();
    if (e.target.closest('[data-player-prev]')) return Player.prev();
    if (e.target.closest('[data-player-mute]')) { Player.audio.muted = !Player.audio.muted; return; }
  });

  document.addEventListener('input', function (e) {
    var t = e.target;
    if (t.matches('[data-player-seek]')) {
      t.dataset.dragging = '1';
      t.style.setProperty('--val', t.value + '%');
    } else if (t.matches('[data-player-volume]')) {
      var a = Player.audio;
      a.muted = false;
      a.volume = t.value / 100;
      localStorage.setItem('passeri:volume', a.volume);
    } else if (t.matches('[data-counter-for]') || t.dataset.counter !== undefined) {
      updateCounter(t);
    }
  });

  document.addEventListener('change', function (e) {
    var t = e.target;
    if (t.matches('[data-player-seek]')) {
      if (Player.audio.duration) Player.seekRatio(t.value / 100);
      delete t.dataset.dragging;
    } else if (t.matches('.dropzone input[type=file]')) {
      showFile(t);
    }
  });

  // Barra espaciadora = play/pausa (salvo escribiendo)
  document.addEventListener('keydown', function (e) {
    if (e.code !== 'Space' || e.target.closest('input, textarea, select, button, [contenteditable]')) return;
    if (!Player.current) return;
    e.preventDefault();
    Player.toggle();
  });

  /* ------------------------------------------------------------------ */
  /* Tema claro / oscuro                                                 */
  /* ------------------------------------------------------------------ */
  document.addEventListener('click', function (e) {
    if (!e.target.closest('[data-theme-toggle]')) return;
    var root = document.documentElement;
    var next = root.dataset.theme === 'light' ? 'dark' : 'light';
    root.dataset.theme = next;
    localStorage.setItem('passeri:theme', next);
  });

  /* ------------------------------------------------------------------ */
  /* Avisos (flash)                                                      */
  /* ------------------------------------------------------------------ */
  function dismiss(toast) {
    if (!toast || toast.classList.contains('is-leaving')) return;
    toast.classList.add('is-leaving');
    setTimeout(function () { toast.remove(); }, 260);
  }
  document.addEventListener('click', function (e) {
    var close = e.target.closest('[data-toast-close]');
    if (close) dismiss(close.closest('.toast'));
  });

  /* ------------------------------------------------------------------ */
  /* Subida de archivos con vista previa                                 */
  /* ------------------------------------------------------------------ */
  function showFile(input) {
    var zone = input.closest('.dropzone');
    var file = input.files && input.files[0];
    if (!zone || !file) return;
    zone.classList.add('has-file');
    var name = $('[data-file-name]', zone);
    if (name) name.textContent = file.name + ' · ' + (file.size / 1048576).toFixed(1) + ' MB';
    if (zone.dataset.preview !== undefined && file.type.indexOf('image/') === 0) {
      var img = $('img', zone) || zone.insertBefore(document.createElement('img'), zone.firstChild);
      img.src = URL.createObjectURL(file);
      img.alt = '';
      zone.classList.add('has-preview');
    }
    // Rellena el título a partir del nombre del archivo de audio si está vacío
    var target = input.dataset.fillTitle && document.getElementById(input.dataset.fillTitle);
    if (target && !target.value) {
      target.value = file.name.replace(/\.[^.]+$/, '').replace(/[_-]+/g, ' ').trim().slice(0, 60);
      updateCounter(target);
    }
  }
  ['dragenter', 'dragover'].forEach(function (ev) {
    document.addEventListener(ev, function (e) {
      var zone = e.target.closest && e.target.closest('.dropzone');
      if (zone) zone.classList.add('is-dragover');
    });
  });
  ['dragleave', 'drop'].forEach(function (ev) {
    document.addEventListener(ev, function (e) {
      var zone = e.target.closest && e.target.closest('.dropzone');
      if (zone) zone.classList.remove('is-dragover');
    });
  });

  /* Contador de caracteres */
  function updateCounter(input) {
    var out = document.querySelector('[data-counter-of="' + input.id + '"]');
    if (out && input.maxLength > 0) out.textContent = input.value.length + ' / ' + input.maxLength;
  }

  /* Cierra los menús desplegables al hacer clic fuera */
  document.addEventListener('click', function (e) {
    $$('details.menu[open]').forEach(function (d) { if (!d.contains(e.target)) d.removeAttribute('open'); });
  });

  /* Envía el comentario con Ctrl/Cmd + Enter */
  document.addEventListener('keydown', function (e) {
    if (e.key === 'Enter' && (e.ctrlKey || e.metaKey) && e.target.matches('textarea')) {
      var form = e.target.closest('form');
      if (form) form.requestSubmit();
    }
  });

  /* ------------------------------------------------------------------ */
  /* Cada carga de página (inicial o de Turbo)                           */
  /* ------------------------------------------------------------------ */
  function onLoad() {
    Player.init();
    Player.render();
    $$('[data-counter-of]').forEach(function (out) {
      var input = document.getElementById(out.dataset.counterOf);
      if (input) updateCounter(input);
    });
    $$('.toast').forEach(function (t) { setTimeout(function () { dismiss(t); }, 4500); });
  }
  document.addEventListener('turbo:load', onLoad);
  document.addEventListener('turbo:frame-load', function () { Player.render(); });
  document.addEventListener('turbo:before-stream-render', function () { setTimeout(function () { Player.render(); }, 0); });
  if (document.readyState !== 'loading') onLoad();
  else document.addEventListener('DOMContentLoaded', onLoad);

  /* Compartir: menú nativo del móvil o, si no existe, copiar el enlace */
  function toast(message, kind) {
    var box = document.getElementById('toasts');
    if (!box) return;
    var t = document.createElement('div');
    t.className = 'toast toast--' + (kind || 'success');
    t.setAttribute('role', 'status');
    t.innerHTML = '<span class="toast__dot"></span><span></span>';
    t.lastChild.textContent = message;
    box.appendChild(t);
    setTimeout(function () { dismiss(t); }, 3000);
  }
  document.addEventListener('click', function (e) {
    var btn = e.target.closest('[data-share-url]');
    if (!btn) return;
    var data = { title: btn.dataset.shareTitle, text: btn.dataset.shareText, url: btn.dataset.shareUrl };
    if (navigator.share && /Mobi|Android|iPhone|iPad/i.test(navigator.userAgent)) {
      navigator.share(data).catch(function () {});
      return;
    }
    var done = function () { toast('Enlace copiado. ¡Pégalo donde quieras!'); };
    // Respaldo para navegadores que bloquean el portapapeles moderno
    var legacyCopy = function () {
      var area = document.createElement('textarea');
      area.value = data.url;
      area.setAttribute('readonly', '');
      area.style.cssText = 'position:fixed;opacity:0;top:0;left:0';
      document.body.appendChild(area);
      area.select();
      var ok = false;
      try { ok = document.execCommand('copy'); } catch (err) { ok = false; }
      area.remove();
      if (ok) done(); else toast('Copia este enlace: ' + data.url, 'info');
    };
    if (navigator.clipboard && window.isSecureContext) {
      navigator.clipboard.writeText(data.url).then(done, legacyCopy);
    } else {
      legacyCopy();
    }
  });

  /* Botón "Reproducir todo" y bloqueo de doble envío en formularios sin Turbo */
  document.addEventListener('click', function (e) {
    if (!e.target.closest('[data-play-all]')) return;
    var first = $('.content [data-track-id]');
    if (first) Player.playFromNode(first);
  });
  document.addEventListener('submit', function (e) {
    var form = e.target;
    if (form.dataset.turbo !== 'false') return;
    $$('button[type=submit], button:not([type])', form).forEach(function (b) {
      setTimeout(function () {
        b.disabled = true;
        b.textContent = form.enctype === 'multipart/form-data' ? 'Subiendo…' : 'Enviando…';
      }, 0);
    });
  });

  /* ------------------------------------------------------------------ */
  /* Compositor de píos: elegir canción y el fragmento que se cita       */
  /* ------------------------------------------------------------------ */
  var previews = [];

  function clipState(part) {
    if (!part._clip) part._clip = { start: 0, length: 15, duration: 0, audio: null };
    return part._clip;
  }

  function setField(part, name, value) {
    var f = $('[data-clip-field="' + name + '"]', part);
    if (f) f.value = value;
  }

  function stopPreviews() {
    previews.forEach(function (a) { if (!a.paused) a.pause(); });
  }

  function updateClip(part) {
    var st = clipState(part);
    var dur = st.duration;
    var len = dur ? Math.min(st.length, dur) : st.length;
    if (dur) st.start = Math.min(Math.max(st.start, 0), Math.max(dur - len, 0));
    else st.start = Math.max(st.start, 0);
    setField(part, 'clip_start', st.start.toFixed(2));
    setField(part, 'clip_end', (st.start + len).toFixed(2));
    setField(part, 'track_duration', dur ? dur.toFixed(2) : '');
    var win = $('[data-editor-window]', part);
    if (win) {
      win.style.left = dur ? (st.start / dur) * 100 + '%' : '0';
      win.style.width = dur ? (len / dur) * 100 + '%' : '0';
      win.classList.toggle('is-ready', !!dur);
    }
    var label = $('[data-editor-range]', part);
    if (label) label.textContent = fmt(st.start) + ' – ' + fmt(st.start + len) + ' · ' + Math.round(len) + ' s';
  }

  function selectSong(part, song, waveHTML) {
    var st = clipState(part);
    if (st.audio) { st.audio.pause(); previews.splice(previews.indexOf(st.audio), 1); }
    st.duration = 0;
    st.start = song.start != null ? Math.max(parseFloat(song.start) || 0, 0) : 0;
    if (song.length) {
      st.length = Math.round(parseFloat(song.length));
      $$('[data-clip-length]', part).forEach(function (b) { b.classList.toggle('is-active', parseInt(b.dataset.clipLength, 10) === st.length); });
    }

    setField(part, 'post_id', song.id);
    var editor = $('[data-clip-editor]', part);
    $('[data-editor-title]', editor).textContent = song.title;
    $('[data-editor-artist]', editor).textContent = song.artist;
    $('[data-editor-art]', editor).innerHTML = song.cover ? '<img alt="" src="' + song.cover + '">' : '';
    var wave = $('[data-editor-wave]', editor);
    $$('.wave', wave).forEach(function (w) { w.remove(); });
    if (waveHTML) wave.insertAdjacentHTML('afterbegin', waveHTML);
    $$('[data-wave]', wave).forEach(function (w) { w.removeAttribute('data-wave'); w.removeAttribute('title'); });

    var audio = new Audio();
    audio.preload = 'metadata';
    audio.src = song.src;
    st.audio = audio;
    previews.push(audio);
    var btn = $('[data-clip-preview]', editor);
    var head = $('[data-editor-playhead]', editor);
    audio.addEventListener('loadedmetadata', function () {
      st.duration = audio.duration || 0;
      // Si llega un segundo concreto (?t=84), el fragmento empieza un poco antes
      if (song.start != null && !song.length && st.start > 0) st.start = Math.max(st.start - 2, 0);
      updateClip(part);
    });
    audio.addEventListener('timeupdate', function () {
      if (st.duration) head.style.left = (audio.currentTime / st.duration) * 100 + '%';
      var end = st.start + Math.min(st.length, st.duration || st.length);
      if (audio.currentTime >= end) audio.pause();
    });
    audio.addEventListener('play', function () { btn.classList.add('is-playing'); head.classList.add('is-visible'); });
    audio.addEventListener('pause', function () { btn.classList.remove('is-playing'); });

    editor.hidden = false;
    $('[data-song-picker]', part).hidden = true;
    var add = $('[data-composer-add] span', part);
    if (add) add.textContent = 'Cambiar canción';
    updateClip(part);
  }

  function removeSong(part) {
    var st = clipState(part);
    if (st.audio) st.audio.pause();
    ['post_id', 'clip_start', 'clip_end', 'track_duration'].forEach(function (n) { setField(part, n, ''); });
    $('[data-clip-editor]', part).hidden = true;
    var add = $('[data-composer-add] span', part);
    if (add) add.textContent = 'Añadir fragmento';
  }

  function loadSongs(picker, query) {
    var box = $('[data-song-results]', picker);
    var url = picker.dataset.url + '?q=' + encodeURIComponent(query || '');
    picker._req = url;
    fetch(url, { headers: { Accept: 'text/html' }, credentials: 'same-origin' })
      .then(function (r) { return r.text(); })
      .then(function (html) { if (picker._req === url) box.innerHTML = html; })
      .catch(function () { box.innerHTML = '<p class="subtle" style="padding:12px">No se pudo buscar. Inténtalo de nuevo.</p>'; });
  }

  document.addEventListener('click', function (e) {
    var part = e.target.closest('[data-composer-part]');
    if (!part) return;

    if (e.target.closest('[data-composer-add]')) {
      var picker = $('[data-song-picker]', part);
      picker.hidden = !picker.hidden;
      if (!picker.hidden) {
        if (!$('[data-song-results]', picker).children.length) loadSongs(picker, '');
        $('[data-song-search]', picker).focus();
      }
      return;
    }
    var pick = e.target.closest('[data-song-pick]');
    if (pick) {
      var tpl = $('template', pick);
      selectSong(part, pick.dataset, tpl ? tpl.innerHTML : '');
      return;
    }
    if (e.target.closest('[data-clip-remove]')) return removeSong(part);

    var len = e.target.closest('[data-clip-length]');
    if (len) {
      var st = clipState(part);
      st.length = parseInt(len.dataset.clipLength, 10);
      $$('[data-clip-length]', part).forEach(function (b) { b.classList.toggle('is-active', b === len); });
      updateClip(part);
      return;
    }
    if (e.target.closest('[data-clip-preview]')) {
      var s = clipState(part);
      if (!s.audio) return;
      if (s.audio.paused) {
        if (Player.audio && !Player.audio.paused) Player.audio.pause();
        stopPreviews();
        s.audio.currentTime = s.start;
        s.audio.play().catch(function () {});
      } else {
        s.audio.pause();
      }
    }
  });

  // Arrastrar sobre la onda mueve el fragmento (centrado donde está el dedo/ratón)
  function dragClip(e, wave) {
    var part = wave.closest('[data-composer-part]');
    var st = clipState(part);
    if (!st.duration) return;
    var rect = wave.getBoundingClientRect();
    var ratio = Math.min(Math.max((e.clientX - rect.left) / rect.width, 0), 1);
    st.start = ratio * st.duration - Math.min(st.length, st.duration) / 2;
    updateClip(part);
  }
  document.addEventListener('pointerdown', function (e) {
    var wave = e.target.closest('[data-editor-wave]');
    if (!wave) return;
    e.preventDefault();
    wave.setPointerCapture(e.pointerId);
    wave._dragging = true;
    dragClip(e, wave);
  });
  document.addEventListener('pointermove', function (e) {
    var wave = e.target.closest && e.target.closest('[data-editor-wave]');
    if (wave && wave._dragging) dragClip(e, wave);
  });
  document.addEventListener('pointerup', function (e) {
    var wave = e.target.closest && e.target.closest('[data-editor-wave]');
    if (!wave || !wave._dragging) return;
    wave._dragging = false;
    // Al soltar, se escucha el fragmento elegido
    var st = clipState(wave.closest('[data-composer-part]'));
    if (st.audio) {
      if (Player.audio && !Player.audio.paused) Player.audio.pause();
      stopPreviews();
      st.audio.currentTime = st.start;
      st.audio.play().catch(function () {});
    }
  });

  var searchTimer;
  document.addEventListener('input', function (e) {
    if (!e.target.matches('[data-song-search]')) return;
    var picker = e.target.closest('[data-song-picker]');
    clearTimeout(searchTimer);
    searchTimer = setTimeout(function () { loadSongs(picker, e.target.value.trim()); }, 250);
  });
  document.addEventListener('keydown', function (e) {
    if (e.key === 'Enter' && e.target.matches('[data-song-search]')) e.preventDefault();
  });

  document.addEventListener('passeri:player-start', stopPreviews);
  document.addEventListener('turbo:before-visit', stopPreviews);
  // "Citar momento" en la página de una canción: lleva el segundo que está sonando
  document.addEventListener('click', function (e) {
    var link = e.target.closest('[data-quote-link]');
    if (!link) return;
    var node = link.closest('[data-track-id]');
    var cur = Player.current;
    if (!node || !cur || cur.id !== node.dataset.trackId || !Player.audio.currentTime) return;
    var url = new URL(link.href, location.href);
    url.searchParams.set('t', Math.floor(Player.audio.currentTime));
    link.href = url.toString();
  });

  /* ------------------------------------------------------------------ */
  /* Notas de voz: se graban en el navegador y viajan con el formulario  */
  /* ------------------------------------------------------------------ */
  var VOICE_MAX = 60;
  var rec = null; // grabación en curso: { recorder, stream, part, chunks, started, timer, cancelled }

  function voiceMime() {
    if (!window.MediaRecorder || !MediaRecorder.isTypeSupported) return '';
    return ['audio/webm;codecs=opus', 'audio/webm', 'audio/mp4', 'audio/ogg;codecs=opus']
      .filter(function (t) { return MediaRecorder.isTypeSupported(t); })[0] || '';
  }

  function voiceUI(part, state) {
    var box = $('[data-voice-rec]', part);
    box.hidden = state === 'idle';
    $('[data-voice-live]', part).hidden = state !== 'live';
    $('[data-voice-done]', part).hidden = state !== 'done';
    $('[data-voice-start]', part).hidden = state !== 'idle';
    var input = $('[data-composer-input]', part);
    // Con nota de voz el texto es opcional
    input.required = state !== 'done';
    if (!input.dataset.placeholder) input.dataset.placeholder = input.placeholder;
    input.placeholder = state === 'done' ? 'Añade un texto (opcional)' : input.dataset.placeholder;
  }

  function discardVoice(part) {
    var file = $('[data-voice-file]', part);
    file.value = '';
    $('[data-voice-duration]', part).value = '';
    if (part._voice) { part._voice.pause(); URL.revokeObjectURL(part._voice.src); part._voice = null; }
    voiceUI(part, 'idle');
  }

  function finishRecording(r) {
    if (rec === r) rec = null;
    clearInterval(r.timer);
    r.stream.getTracks().forEach(function (t) { t.stop(); });
    if (r.cancelled) { if (!rec || rec.part !== r.part) voiceUI(r.part, 'idle'); return; }

    var secs = Math.min((Date.now() - r.started) / 1000, VOICE_MAX);
    if (secs < 1) { voiceUI(r.part, 'idle'); toast('La nota de voz es demasiado corta.', 'info'); return; }
    var type = (r.recorder.mimeType || r.chunks[0] && r.chunks[0].type || 'audio/webm').split(';')[0];
    var ext = type.indexOf('mp4') > -1 ? 'm4a' : type.indexOf('ogg') > -1 ? 'ogg' : 'webm';
    var blob = new Blob(r.chunks, { type: type });
    var file = new File([blob], 'nota-de-voz.' + ext, { type: type });

    var dt = new DataTransfer();
    dt.items.add(file);
    $('[data-voice-file]', r.part).files = dt.files;
    $('[data-voice-duration]', r.part).value = secs.toFixed(1);
    $('[data-voice-length]', r.part).textContent = fmt(secs);

    var audio = new Audio(URL.createObjectURL(blob));
    var btn = $('[data-voice-preview]', r.part);
    audio.addEventListener('play', function () { btn.classList.add('is-playing'); });
    audio.addEventListener('pause', function () { btn.classList.remove('is-playing'); });
    audio.addEventListener('ended', function () { btn.classList.remove('is-playing'); });
    r.part._voice = audio;
    previews.push(audio);
    voiceUI(r.part, 'done');
  }

  function startRecording(part) {
    if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia || !window.MediaRecorder) {
      toast('Tu navegador no permite grabar audio.', 'error');
      return;
    }
    if (rec) { rec.cancelled = true; rec.recorder.stop(); }
    stopPreviews();
    if (Player.audio && !Player.audio.paused) Player.audio.pause();

    navigator.mediaDevices.getUserMedia({ audio: true }).then(function (stream) {
      var mime = voiceMime();
      var recorder = new MediaRecorder(stream, mime ? { mimeType: mime } : undefined);
      rec = { recorder: recorder, stream: stream, part: part, chunks: [], started: Date.now(), cancelled: false };
      var current = rec;
      recorder.addEventListener('dataavailable', function (e) { if (e.data && e.data.size) current.chunks.push(e.data); });
      recorder.addEventListener('stop', function () { finishRecording(current); });
      recorder.start(250);
      voiceUI(part, 'live');
      var timer = $('[data-voice-timer]', part);
      timer.textContent = '0:00';
      current.timer = setInterval(function () {
        var secs = (Date.now() - current.started) / 1000;
        timer.textContent = fmt(secs);
        if (secs >= VOICE_MAX && recorder.state === 'recording') recorder.stop();
      }, 250);
    }).catch(function () {
      toast('No se pudo usar el micrófono. Revisa los permisos del navegador.', 'error');
    });
  }

  document.addEventListener('click', function (e) {
    var part = e.target.closest('[data-composer-part]');
    if (!part) return;
    if (e.target.closest('[data-voice-start]')) return startRecording(part);
    if (e.target.closest('[data-voice-stop]')) { if (rec && rec.part === part) rec.recorder.stop(); return; }
    if (e.target.closest('[data-voice-cancel]')) {
      if (rec && rec.part === part) { rec.cancelled = true; rec.recorder.stop(); }
      return;
    }
    if (e.target.closest('[data-voice-discard]')) return discardVoice(part);
    if (e.target.closest('[data-voice-preview]') && part._voice) {
      var a = part._voice;
      if (a.paused) { stopPreviews(); if (Player.audio && !Player.audio.paused) Player.audio.pause(); a.currentTime = 0; a.play(); }
      else a.pause();
    }
  });
  // Si se sale de la página grabando, se corta la grabación
  document.addEventListener('turbo:before-visit', function () {
    if (rec) { rec.cancelled = true; rec.recorder.stop(); }
  });

  // "Reproducir hilo": todos los fragmentos seguidos, desde el primero
  document.addEventListener('click', function (e) {
    if (!e.target.closest('[data-play-thread]')) return;
    var first = $('[data-thread] [data-track-id]');
    if (!first) return;
    var cur = Player.current;
    if (cur && Player.chain && !Player.audio.paused) { Player.audio.pause(); return; }
    Player.playFromNode(first);
  });

  // Hilos: varias partes en el mismo compositor
  function syncParts(form) {
    var parts = $$('[data-parts] > [data-composer-part]', form);
    var many = parts.length > 1;
    form.classList.toggle('is-thread', many);
    var label = $('[data-submit-label]', form);
    if (label) label.textContent = many ? label.dataset.many : label.dataset.single;
    var add = $('[data-part-add]', form);
    if (add) add.hidden = parts.length >= parseInt(form.dataset.maxParts || '10', 10);
  }

  document.addEventListener('click', function (e) {
    var addPart = e.target.closest('[data-part-add]');
    if (addPart) {
      var form = addPart.closest('form[data-composer]');
      var tpl = $('template[data-part-template]', form);
      var index = parseInt(form.dataset.nextIndex || '1', 10);
      form.dataset.nextIndex = index + 1;
      var box = document.createElement('div');
      box.innerHTML = tpl.innerHTML.replace(/__INDEX__/g, index);
      var part = box.firstElementChild;
      $('[data-parts]', form).appendChild(part);
      syncParts(form);
      var input = $('[data-composer-input]', part);
      updateCounter(input);
      input.focus();
      return;
    }
    var removePart = e.target.closest('[data-part-remove]');
    if (removePart) {
      var p = removePart.closest('[data-composer-part]');
      var f = p.closest('form[data-composer]');
      var st = p._clip;
      if (st && st.audio) st.audio.pause();
      p.remove();
      syncParts(f);
      var last = $$('[data-composer-input]', f).pop();
      if (last) last.focus();
    }
  });

  function initComposers() {
    $$('form[data-composer]').forEach(syncParts);
    $$('[data-composer-part][data-preset]').forEach(function (part) {
      if (part._presetDone || !part.dataset.preset) return;
      part._presetDone = true;
      var tpl = $('template[data-preset-wave]', part);
      try { selectSong(part, JSON.parse(part.dataset.preset), tpl ? tpl.innerHTML : ''); } catch (err) { /* sin preset */ }
    });
  }
  document.addEventListener('turbo:load', initComposers);
  if (document.readyState !== 'loading') initComposers();
  else document.addEventListener('DOMContentLoaded', initComposers);

  window.PasseriPlayer = Player;
})();
