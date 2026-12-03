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
      audio.addEventListener('timeupdate', function () { self.progress(); });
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
    collectQueue: function () {
      var seen = {};
      return $$('[data-track-id]').reduce(function (list, node) {
        var id = node.dataset.trackId;
        if (!node.dataset.trackSrc || seen[id]) return list;
        seen[id] = true;
        list.push({
          id: id,
          src: node.dataset.trackSrc,
          title: node.dataset.trackTitle,
          artist: node.dataset.trackArtist,
          cover: node.dataset.trackCover,
          url: node.dataset.trackUrl,
          playUrl: node.dataset.trackPlayUrl
        });
        return list;
      }, []);
    },

    playFromNode: function (node, startRatio) {
      var id = node.dataset.trackId;
      var audio = this.audio;
      if (this.current && this.current.id === id) {
        if (startRatio != null && audio.duration) { audio.currentTime = audio.duration * startRatio; audio.play(); return; }
        audio.paused ? audio.play() : audio.pause();
        return;
      }
      this.queue = this.collectQueue();
      this.index = this.queue.findIndex(function (t) { return t.id === id; });
      this.load(startRatio);
    },

    load: function (startRatio) {
      var t = this.current;
      if (!t) return;
      var audio = this.audio;
      audio.src = t.src;
      if (startRatio) {
        audio.addEventListener('loadedmetadata', function once() {
          audio.removeEventListener('loadedmetadata', once);
          audio.currentTime = audio.duration * startRatio;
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
    },

    toggle: function () {
      var audio = this.audio;
      if (!this.current) {
        var first = $('[data-track-id]');
        if (first) this.playFromNode(first);
        return;
      }
      audio.paused ? audio.play() : audio.pause();
    },

    next: function (auto) {
      if (this.index < this.queue.length - 1) { this.index++; this.load(); }
      else if (auto) { this.audio.currentTime = 0; this.render(); }
    },

    prev: function () {
      var audio = this.audio;
      if (audio.currentTime > 3 || this.index <= 0) { audio.currentTime = 0; return; }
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
      var dur = audio.duration || 0, cur = audio.currentTime || 0;
      var pct = dur ? (cur / dur) * 100 : 0;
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
      var a = Player.audio;
      if (a.duration) a.currentTime = (t.value / 100) * a.duration;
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

  window.PasseriPlayer = Player;
})();
