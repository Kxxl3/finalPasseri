module ApplicationHelper
  FLASH_KINDS = { 'notice' => 'success', 'success' => 'success', 'alert' => 'error', 'error' => 'error' }.freeze

  def flash_kind(level)
    FLASH_KINDS.fetch(level.to_s, 'info')
  end

  def print_username(user)
    user.handle
  end

  def avatar_for(user, size: 40, klass: nil)
    classes = ['avatar', klass].compact.join(' ')
    style = "width:#{size}px;height:#{size}px"
    if user.user_photo.attached?
      image_tag(url_for(user.user_photo), alt: user.display_name, class: classes, style: style, loading: 'lazy')
    else
      hue = (user.id.to_i * 47) % 360
      content_tag(:span, user.display_name.first.upcase, class: "#{classes} avatar--initial",
                  style: "#{style};font-size:#{(size * 0.42).round}px;--hue:#{hue}", 'aria-hidden': true)
    end
  end

  def cover_for(post, klass: 'cover-img')
    if post.photo.attached?
      image_tag(url_for(post.photo), alt: "Portada de #{post.title}", class: klass, loading: 'lazy')
    else
      content_tag(:div, icon('music', size: 28), class: "#{klass} cover-img--empty")
    end
  end

  # "ahora", "5 min", "3 h", "2 d", "3 sem" o la fecha corta
  def short_time_ago(time)
    secs = (Time.current - time).to_i
    return 'ahora' if secs < 60
    return "#{secs / 60} min" if secs < 3600
    return "#{secs / 3600} h" if secs < 86_400
    return "#{secs / 86_400} d" if secs < 7 * 86_400
    return "#{secs / (7 * 86_400)} sem" if secs < 30 * 86_400

    l(time.to_date, format: (time.year == Time.current.year ? :short : :default))
  end

  def compact_number(n)
    n = n.to_i
    return n.to_s if n < 1000
    return "#{(n / 1000.0).round(1).to_s.sub(/\.0$/, '')} k" if n < 1_000_000

    "#{(n / 1_000_000.0).round(1).to_s.sub(/\.0$/, '')} M"
  end

  def nav_link(label, path, icon_name, match: nil)
    active = match ? Array(match).any? { |m| current_page?(m) } : current_page?(path)
    link_to path, class: "nav-link#{' is-active' if active}", 'aria-current': (active ? 'page' : nil) do
      safe_join([icon(icon_name), content_tag(:span, label)])
    end
  end

  # Datos que necesita el reproductor global para una canción
  def track_data(post)
    {
      track_id: post.id,
      track_src: url_for(post.file),
      track_title: post.title,
      track_artist: post.user.display_name,
      track_cover: post.photo.attached? ? url_for(post.photo) : '',
      track_url: post_path(post),
      track_play_url: play_post_path(post)
    }
  end

  ICONS = {
    'home' => '<path d="M3 10.5 12 3l9 7.5"/><path d="M5 9.5V21h14V9.5"/>',
    'compass' => '<circle cx="12" cy="12" r="9"/><path d="m15.5 8.5-2 5-5 2 2-5z"/>',
    'flame' => '<path d="M12 3c1 3.5 5 5.5 5 10a5 5 0 0 1-10 0c0-2.5 1.5-4 2.5-5 .3 2 1.2 3 2.5 3-1-3 0-6 0-8z"/>',
    'users' => '<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20c.5-3.5 3.2-5.5 6.5-5.5s6 2 6.5 5.5"/><path d="M16 4.6a3.5 3.5 0 0 1 0 6.8M18 14.8c2 .7 3.2 2.5 3.5 5.2"/>',
    'heart' => '<path d="M12 20.5s-8-4.6-8-10.5a4.5 4.5 0 0 1 8-2.8A4.5 4.5 0 0 1 20 10c0 5.9-8 10.5-8 10.5z"/>',
    'search' => '<circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/>',
    'upload' => '<path d="M12 16V4"/><path d="m7 9 5-5 5 5"/><path d="M4 16v3a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-3"/>',
    'plus' => '<path d="M12 5v14M5 12h14"/>',
    'play' => '<path d="M7 4.5v15l12.5-7.5z" fill="currentColor" stroke="none"/>',
    'pause' => '<rect x="6" y="4.5" width="4" height="15" rx="1" fill="currentColor" stroke="none"/><rect x="14" y="4.5" width="4" height="15" rx="1" fill="currentColor" stroke="none"/>',
    'skip-back' => '<path d="M18 5v14L8 12z" fill="currentColor" stroke="none"/><path d="M6 5v14"/>',
    'skip-forward' => '<path d="M6 5v14l10-7z" fill="currentColor" stroke="none"/><path d="M18 5v14"/>',
    'volume' => '<path d="M4 9.5v5h4l5 4.5V5L8 9.5z"/><path d="M16.5 8.5a5 5 0 0 1 0 7M19 6a8.5 8.5 0 0 1 0 12"/>',
    'volume-x' => '<path d="M4 9.5v5h4l5 4.5V5L8 9.5z"/><path d="m17 9.5 5 5M22 9.5l-5 5"/>',
    'message' => '<path d="M4 5h16v11H9l-5 4z"/>',
    'trash' => '<path d="M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3"/>',
    'edit' => '<path d="M4 20h4L19 9l-4-4L4 16z"/><path d="m13.5 6.5 4 4"/>',
    'settings' => '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/>',
    'logout' => '<path d="M15 4h4v16h-4"/><path d="M10 8l-4 4 4 4M6 12h10"/>',
    'music' => '<path d="M9 18V5l11-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="17" cy="16" r="3"/>',
    'headphones' => '<path d="M4 17v-5a8 8 0 0 1 16 0v5"/><rect x="3" y="14" width="4" height="6" rx="1.5"/><rect x="17" y="14" width="4" height="6" rx="1.5"/>',
    'image' => '<rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="9" cy="10" r="2"/><path d="m21 16-5-5-9 9"/>',
    'x' => '<path d="M6 6l12 12M18 6 6 18"/>',
    'mic' => '<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0 0 14 0M12 18v3"/>',
    'stop' => '<rect x="6" y="6" width="12" height="12" rx="2"/>',
    'check' => '<path d="m5 12.5 4.5 4.5L19 7.5"/>',
    'arrow-left' => '<path d="M19 12H5M11 6l-6 6 6 6"/>',
    'user-plus' => '<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20c.5-3.5 3.2-5.5 6.5-5.5s6 2 6.5 5.5M19 8v6M16 11h6"/>',
    'user-check' => '<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20c.5-3.5 3.2-5.5 6.5-5.5s6 2 6.5 5.5M16 11l2 2 4-4"/>',
    'google' => '<path d="M21.6 12.2c0-.7-.1-1.4-.2-2H12v3.8h5.4a4.6 4.6 0 0 1-2 3v2.5h3.2c1.9-1.7 3-4.3 3-7.3z" fill="#4285F4" stroke="none"/><path d="M12 22c2.7 0 5-.9 6.6-2.4l-3.2-2.5c-.9.6-2 1-3.4 1-2.6 0-4.8-1.8-5.6-4.1H3.1v2.6A10 10 0 0 0 12 22z" fill="#34A853" stroke="none"/><path d="M6.4 14c-.2-.6-.3-1.3-.3-2s.1-1.4.3-2V7.4H3.1a10 10 0 0 0 0 9.2z" fill="#FBBC05" stroke="none"/><path d="M12 5.9c1.5 0 2.8.5 3.8 1.5l2.9-2.9A10 10 0 0 0 3.1 7.4L6.4 10c.8-2.3 3-4.1 5.6-4.1z" fill="#EA4335" stroke="none"/>',
    'sun' => '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/>',
    'moon' => '<path d="M20 14.5A8 8 0 0 1 9.5 4 8 8 0 1 0 20 14.5z"/>',
    'repeat' => '<path d="M17 2l3 3-3 3"/><path d="M4 11V9a4 4 0 0 1 4-4h12"/><path d="M7 22l-3-3 3-3"/><path d="M20 13v2a4 4 0 0 1-4 4H4"/>',
    'share' => '<circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><path d="m8.6 13.5 6.8 4M15.4 6.5l-6.8 4"/>',
    'bell' => '<path d="M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9"/><path d="M10.3 21a1.9 1.9 0 0 0 3.4 0"/>',
    'quote' => '<path d="M7 7h4v4c0 3-2 5-4 6M15 7h4v4c0 3-2 5-4 6"/>',
    'send' => '<path d="M21 3 10 14M21 3l-7 18-4-7-7-4z"/>',
    'list' => '<path d="M8 6h13M8 12h13M8 18h9M3.5 6h.01M3.5 12h.01M3.5 18h.01"/>'
  }.freeze

  def icon(name, size: 20, klass: nil)
    paths = ICONS.fetch(name.to_s)
    content_tag(:svg, paths.html_safe, class: ['icon', klass].compact.join(' '), width: size, height: size,
                viewBox: '0 0 24 24', fill: 'none', stroke: 'currentColor', 'stroke-width': 1.8,
                'stroke-linecap': 'round', 'stroke-linejoin': 'round', 'aria-hidden': true)
  end
end
